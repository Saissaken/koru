import AdBlockRules
import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Blocks ads and trackers with EasyList and EasyPrivacy, compiled to WebKit content rules.
/// WebKit applies the rules itself, so blocking costs no JavaScript and the lists never see your pages.
/// The lists are downloaded, not bundled (they have their own licenses), and refreshed every few days.
@MainActor
public final class AdBlockFeature: BrowserFeature {
    public let id = "adblock"
    public let displayName = String(localized: "Ad blocker")
    public let summary = String(localized: "Blocks ads and trackers with EasyList and EasyPrivacy.")
    public let isEnabledByDefault = true
    public let commands = AdBlockCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(AdBlockCommands.descriptors.map(\.id))

    /// Lists older than this are downloaded again at launch.
    static let refreshInterval: TimeInterval = 4 * 24 * 60 * 60
    static let identifierPrefix = "koru.adblock."

    private let sources: [FilterListSource]
    private weak var host: (any FeatureHost)?
    private var sites = AdBlockSites()
    private var compiled: [WKContentRuleList] = []
    private var state = State()
    /// Converted lists, cut and encoded off the main thread, kept so a site change only needs a compile.
    private var prepared: PreparedRuleLists? {
        didSet { exceptionsCompile = nil }
    }
    /// Whether WebKit takes the prepared lists' exceptions, checked once per conversion, not on each site change.
    private var exceptionsCompile: Bool?
    private var build: Task<Void, Never>?
    /// Estimates what the rules blocked, for the badge and `adblock.status`. WebKit doesn't report its blocks.
    private var matcher: BlockedRequestMatcher?
    /// Requests counted on each page, by web view.
    private var pages: [ObjectIdentifier: PageCount] = [:]
    private lazy var counter = CountingHandler(feature: self)
    /// The profiles the rules went into, so new rules replace old ones there
    /// without reinstalling every feature in every profile.
    private var profiles: [ObjectIdentifier: FeaturePageContent] = [:]

    public init(sources: [FilterListSource] = FilterListSource.builtIn) {
        self.sources = sources
    }

    public func attach(to host: any FeatureHost) {
        self.host = host
        if let data = BackgroundFileWriter.shared.contents(of: sitesURL), let stored = try? JSONDecoder().decode(AdBlockSites.self, from: data) {
            sites = stored
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = BackgroundFileWriter.shared.contents(of: stateURL), let stored = try? decoder.decode(State.self, from: data) {
            state = stored
            state.phase = .loading
        }
    }

    public func install(in content: FeaturePageContent) {
        profiles = profiles.filter { $0.value.isOpen }
        profiles[content.key] = content
        for list in compiled { content.add(list) }
        content.add(counter, contentWorld: Self.world, name: Self.messageName)
        content.addUserScript(WKUserScript(source: Self.countingScript, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: Self.world))
        if build == nil { startBuild(.launch) }
    }

    // MARK: Commands

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .adblockStatus:
            return try .json(status)
        case .adblockToggleForSite:
            let site: String
            if let typed = invocation.string("site") {
                guard let normalized = AdBlockSites.normalize(typed) else { throw CommandError.invalidValue("site", typed) }
                site = normalized
            } else {
                guard let url = host?.currentURL, let current = AdBlockSites.site(for: url) else {
                    throw CommandError.unavailable("No website is open.")
                }
                site = current
            }
            let block = invocation.boolean("enabled") ?? sites.isAllowed(site)
            sites.setAllowed(site, !block)
            save(sites, to: sitesURL)
            if isOn {
                startBuild(.sitesChanged)
                await build?.value
                if let url = host?.currentURL, let current = AdBlockSites.site(for: url), current == site || current.hasSuffix("." + site) {
                    host?.reloadCurrentPage()
                }
            }
            return CommandResult(block ? "Ads are blocked on \(site)." : "Ads are allowed on \(site).")
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    private var isOn: Bool { host?.isEnabled(featureID: id) ?? false }

    private var status: Status {
        let site = host?.currentURL.flatMap(AdBlockSites.site(for:))
        return Status(
            isEnabled: isOn,
            state: isOn ? state.phase.rawValue : "off",
            ruleCount: state.ruleCount,
            listsUpdatedAt: state.downloadedAt,
            lists: sources.map { .init(id: $0.id, name: $0.name, url: $0.url) },
            site: site,
            isBlockingOnSite: site.map { !sites.isAllowed($0) },
            blockedOnPage: isOn && site != nil ? host?.pageBadge(featureID: id)?.count ?? 0 : nil,
            allowedSites: sites.allowed,
            error: state.error
        )
    }

    // MARK: Building the rules

    private enum Reason { case launch, sitesChanged }

    /// Builds run one after another, so a site change waits for a download in progress.
    private func startBuild(_ reason: Reason) {
        let previous = build
        build = Task { [weak self] in
            await previous?.value
            await self?.rebuild(reason)
        }
    }

    private func rebuild(_ reason: Reason) async {
        if reason == .launch, matcher == nil { matcher = await Self.loadMatcher(from: matcherURL) }
        defer { if matcher == nil { startMatcherFromCache() } }
        if reason == .launch, prepared == nil, await restoreCompiled() {
            // Rules from the last run are ready. Refresh the lists in the background when they're old.
            if let downloaded = state.downloadedAt, Date().timeIntervalSince(downloaded) < Self.refreshInterval { return }
            await refreshLists(forceDownload: true)
            return
        }
        if reason == .sitesChanged, prepared != nil {
            await compileAndInstall()
            return
        }
        await refreshLists(forceDownload: false)
    }

    /// Looks up the rules compiled last time, if they were compiled for the same allowed sites.
    private func restoreCompiled() async -> Bool {
        guard !state.identifiers.isEmpty, state.allowedSites == sites.allowed, state.converterVersion == FilterListConverter.version else { return false }
        var lists: [WKContentRuleList] = []
        for identifier in state.identifiers {
            guard let list = await Self.lookUp(identifier) else { return false }
            lists.append(list)
        }
        state.phase = .ready
        replaceRules(with: lists)
        return true
    }

    /// Puts new rule lists in every profile in place of the old ones. Synchronous, and each new list
    /// goes in before the old one with another identifier comes out, so no page loads without rules.
    /// A list added under an identifier already there replaces it.
    private func replaceRules(with lists: [WKContentRuleList]) {
        let old = compiled
        compiled = lists
        guard isOn else { return }
        let kept = Set<String>(lists.map { $0.identifier })
        for content in profiles.values where content.isOpen {
            for list in lists { content.add(list) }
            for list in old where !kept.contains(list.identifier) { content.remove(list) }
        }
    }

    /// Reads the lists from disk, downloading the ones missing or old, then converts and compiles them.
    private func refreshLists(forceDownload: Bool) async {
        state.phase = .loading
        var texts: [String] = []
        var downloaded = state.downloadedAt
        for source in sources {
            let file = directory.appendingPathComponent("\(source.id).txt")
            // Filter lists are megabytes: read and write them off the main thread.
            let cached = await Task.detached(priority: .utility) { try? String(contentsOf: file, encoding: .utf8) }.value
            if !forceDownload, let cached, let date = state.downloadedAt, Date().timeIntervalSince(date) < Self.refreshInterval {
                texts.append(cached)
                continue
            }
            if let fresh = await Self.download(source) {
                await Task.detached(priority: .utility) { BackgroundFileWriter.writeNow(Data(fresh.utf8), to: file) }.value
                texts.append(fresh)
                downloaded = Date()
            } else if let cached {
                texts.append(cached)
            } else {
                state.error = "Couldn't download \(source.name)."
            }
        }
        guard !texts.isEmpty else {
            state.phase = .failed
            return
        }
        let lists = texts
        let url = matcherURL
        // Converting, cutting and encoding ~100k rules all happen here, none on the main thread.
        let (ready, counting) = await Task.detached(priority: .utility) {
            let outputs = lists.map { FilterListConverter.convert($0) }
            let counting = BlockedRequestMatcher(outputs)
            Self.saveMatcher(counting, to: url)
            return (PreparedRuleLists(outputs), counting)
        }.value
        prepared = ready
        matcher = counting
        state.downloadedAt = downloaded
        await compileAndInstall()
    }

    /// Compiles the converted rules plus the allowed sites, and puts them in every profile.
    private func compileAndInstall() async {
        guard let prepared else { return }
        state.phase = .loading
        let allow = ContentBlockerJSON.allowRule(for: sites.allowed).map { [$0] } ?? []

        // Exceptions are repeated in every list; if WebKit refuses them, blocking still works without them.
        // Builds run one at a time, so `prepared` can't change while this checks.
        if exceptionsCompile == nil {
            if prepared.exceptions.isEmpty {
                exceptionsCompile = true
            } else {
                exceptionsCompile = await Self.compiles(prepared.exceptions + allow)
            }
        }
        let tail = (exceptionsCompile == true ? prepared.exceptions : []) + allow

        var lists: [(String, WKContentRuleList)] = []
        let encodedTail = await Task.detached(priority: .utility) { ContentBlockerJSON.encode(tail) }.value
        for (index, body) in prepared.encodedChunks.enumerated() {
            let identifier = Self.identifierPrefix + String(index)
            let json = await Task.detached(priority: .utility) { ContentBlockerJSON.joined([body, encodedTail]) }.value
            if let list = await Self.compile(json: json, identifier: identifier) {
                lists.append((identifier, list))
            } else {
                lists += await Self.compileHalves(prepared.chunks[index], tail: tail, identifier: identifier)
            }
        }
        let identifiers = lists.map(\.0)
        for stale in state.identifiers where !identifiers.contains(stale) { await Self.remove(stale) }

        state.identifiers = identifiers
        state.allowedSites = sites.allowed
        state.converterVersion = FilterListConverter.version
        state.ruleCount = prepared.ruleCount
        state.phase = lists.isEmpty ? .failed : .ready
        if lists.isEmpty { state.error = "WebKit couldn't compile the filter lists." } else { state.error = nil }
        save(state, to: stateURL)
        replaceRules(with: lists.map(\.1))
    }

    /// Whether WebKit compiles `rules` as a list of their own. The throwaway list is removed again.
    private static func compiles(_ rules: [ContentBlockerRule]) async -> Bool {
        let identifier = identifierPrefix + "check"
        let compiled = await compile(rules, identifier: identifier) != nil
        await remove(identifier)
        return compiled
    }

    /// Compiles a chunk. If WebKit refuses it, one rule is bad: halves are tried until the bad part is small
    /// enough to drop, so one odd filter never turns blocking off.
    private static func compileSplitting(_ rules: [ContentBlockerRule], tail: [ContentBlockerRule], identifier: String) async -> [(String, WKContentRuleList)] {
        guard !rules.isEmpty else { return [] }
        if let list = await compile(rules + tail, identifier: identifier) { return [(identifier, list)] }
        return await compileHalves(rules, tail: tail, identifier: identifier)
    }

    /// A chunk WebKit refused, tried again in two halves.
    private static func compileHalves(_ rules: [ContentBlockerRule], tail: [ContentBlockerRule], identifier: String) async -> [(String, WKContentRuleList)] {
        guard rules.count > 500 else { return [] }
        let half = rules.count / 2
        return await compileSplitting(Array(rules[..<half]), tail: tail, identifier: identifier + "a")
            + compileSplitting(Array(rules[half...]), tail: tail, identifier: identifier + "b")
    }

    // MARK: Counting blocked requests

    static let world = WKContentWorld.world(name: "koru.adblock")
    static let messageName = "koruAdblockCount"

    /// Collects the addresses the page asks for (elements added to the page and resource timing) in the
    /// feature's own world, and posts each new one once, at most once a second. Requests made by the page's
    /// own scripts with fetch or XMLHttpRequest can't be seen from another world, so the count is an estimate.
    static let countingScript = """
    (() => {
      const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(messageName);
      if (!handler) return;
      const page = Math.random().toString(36).slice(2);
      const seen = new Set();
      let pending = [];
      let timer = 0;
      const post = (message) => { try { handler.postMessage(message); } catch (e) {} };
      const flush = () => {
        timer = 0;
        if (!pending.length) return;
        post({ page, host: location.hostname, urls: pending });
        pending = [];
      };
      const add = (value) => {
        if (typeof value !== 'string' || !value || seen.size >= 5000) return;
        let url;
        try { url = new URL(value, document.baseURI).href; } catch (e) { return; }
        if (!/^(https?|wss?):/.test(url) || seen.has(url)) return;
        seen.add(url);
        pending.push(url);
        if (!timer) timer = setTimeout(flush, 1000);
      };
      const look = (element) => {
        switch (element.tagName) {
          case 'SCRIPT': case 'IMG': case 'IFRAME': case 'EMBED': case 'VIDEO': case 'AUDIO': case 'SOURCE':
            add(element.getAttribute('src')); break;
          case 'LINK':
            if (/stylesheet|preload|prefetch|icon/i.test(element.getAttribute('rel') || '')) add(element.getAttribute('href'));
            break;
        }
      };
      const selector = 'script[src],img[src],iframe[src],embed[src],video[src],audio[src],source[src],link[href]';
      post({ page, reset: true });
      new MutationObserver((records) => {
        for (const record of records) {
          if (record.type === 'attributes') { if (record.target.nodeType === 1) look(record.target); continue; }
          for (const node of record.addedNodes) {
            if (node.nodeType !== 1) continue;
            look(node);
            if (node.firstElementChild) node.querySelectorAll(selector).forEach(look);
          }
        }
      }).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['src', 'href'] });
      try {
        new PerformanceObserver((list) => list.getEntries().forEach((entry) => add(entry.name)))
          .observe({ type: 'resource', buffered: true });
      } catch (e) {}
      addEventListener('pageshow', (event) => {
        if (!event.persisted) return;
        post({ page, reset: true });
        pending = Array.from(seen);
        flush();
      });
    })();
    """

    fileprivate struct PageCount {
        weak var webView: WKWebView?
        var page: String
        var count = 0
    }

    fileprivate func received(_ message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let webView = message.webView,
              let body = message.body as? [String: Any], let page = body["page"] as? String else { return }
        let key = ObjectIdentifier(webView)
        if body["reset"] as? Bool == true {
            pages[key] = PageCount(webView: webView, page: page)
            if pages.count > 64 { pages = pages.filter { $0.value.webView != nil } }
            host?.setBadge(nil, featureID: id, for: webView)
            return
        }
        guard isOn, !compiled.isEmpty, let matcher, var counted = pages[key], counted.page == page,
              let urls = body["urls"] as? [String] else { return }
        let pageHost = body["host"] as? String ?? ""
        guard !sites.isAllowed(pageHost) else { return }
        let found = matcher.blockedCount(of: urls.prefix(1000), onPage: pageHost)
        guard found > 0 else { return }
        counted.count += found
        pages[key] = counted
        let count = counted.count
        let badge = PageBadge(
            symbol: "shield.lefthalf.filled",
            count: count,
            help: String(localized: "About \(count) ads and trackers blocked on this page")
        )
        host?.setBadge(badge, featureID: id, for: webView)
    }

    /// Called off the main thread, where the matcher was built; a failure is logged (`SaveProblems`).
    private nonisolated static func saveMatcher(_ matcher: BlockedRequestMatcher, to url: URL) {
        do {
            try BackgroundFileWriter.writeNow(JSONEncoder().encode(matcher), to: url)
        } catch {
            SaveProblems.shared.report(.encode, url, error)
        }
    }

    private static func loadMatcher(from url: URL) async -> BlockedRequestMatcher? {
        await Task.detached(priority: .utility) {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(BlockedRequestMatcher.self, from: data)
        }.value
    }

    /// For rules restored from WebKit without their lists converted (the first launch after an update):
    /// builds the matcher from the cached lists in the background.
    private func startMatcherFromCache() {
        let files = sources.map { directory.appendingPathComponent("\($0.id).txt") }
        let url = matcherURL
        Task { [weak self] in
            let counting = await Task.detached(priority: .background) { () -> BlockedRequestMatcher? in
                let texts = files.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
                guard !texts.isEmpty else { return nil }
                let counting = BlockedRequestMatcher(texts.map { FilterListConverter.convert($0) })
                Self.saveMatcher(counting, to: url)
                return counting
            }.value
            guard let self, self.matcher == nil else { return }
            self.matcher = counting
        }
    }

    // MARK: WebKit and network

    /// Lets WebKit's rule list cross the continuation; WebKit calls back on the main thread.
    private struct Box: @unchecked Sendable {
        let list: WKContentRuleList?
    }

    private static func compile(_ rules: [ContentBlockerRule], identifier: String) async -> WKContentRuleList? {
        // Encoding 40,000 rules takes a moment; keep it off the main thread.
        let json = await Task.detached(priority: .utility) { ContentBlockerJSON.encode(rules) }.value
        return await compile(json: json, identifier: identifier)
    }

    private static func compile(json: String, identifier: String) async -> WKContentRuleList? {
        let box = await withCheckedContinuation { (continuation: CheckedContinuation<Box, Never>) in
            WKContentRuleListStore.default().compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: json) { list, _ in
                continuation.resume(returning: Box(list: list))
            }
        }
        return box.list
    }

    private static func lookUp(_ identifier: String) async -> WKContentRuleList? {
        let box = await withCheckedContinuation { (continuation: CheckedContinuation<Box, Never>) in
            WKContentRuleListStore.default().lookUpContentRuleList(forIdentifier: identifier) { list, _ in
                continuation.resume(returning: Box(list: list))
            }
        }
        return box.list
    }

    private static func remove(_ identifier: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            WKContentRuleListStore.default().removeContentRuleList(forIdentifier: identifier) { _ in
                continuation.resume()
            }
        }
    }

    private static func download(_ source: FilterListSource) async -> String? {
        var request = URLRequest(url: source.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue("Koru", forHTTPHeaderField: "User-Agent")
        guard let result = try? await URLSession.shared.data(for: request) else { return nil }
        let (data, response) = result
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: data, encoding: .utf8),
              text.hasPrefix("[Adblock") || text.hasPrefix("!") else { return nil }
        return text
    }

    // MARK: Storage

    private var directory: URL {
        host?.storageDirectory(featureID: id) ?? FileManager.default.temporaryDirectory.appendingPathComponent("koru-adblock", isDirectory: true)
    }

    private var sitesURL: URL { directory.appendingPathComponent("Sites.json") }
    private var stateURL: URL { directory.appendingPathComponent("Rules.json") }
    private var matcherURL: URL { directory.appendingPathComponent("Counting.json") }

    /// Written off the main thread and flushed on quit; a failure is logged (`SaveProblems`).
    private func save(_ value: some Encodable, to url: URL) {
        BackgroundFileWriter.shared.write(value, encoder: JSONCoding.pretty(isoDates: true), to: url)
    }
}

// MARK: - Stored and reported data

extension AdBlockFeature {
    struct State: Codable {
        enum Phase: String, Codable { case loading, ready, failed }
        var phase: Phase = .loading
        /// WebKit identifiers of the compiled lists, to find them again at launch.
        var identifiers: [String] = []
        /// The allowed sites those lists were compiled with.
        var allowedSites: [String] = []
        var ruleCount = 0
        var downloadedAt: Date?
        var error: String?
        /// `FilterListConverter.version` the lists were converted with; a new one converts them again.
        var converterVersion = 0

        enum CodingKeys: String, CodingKey { case identifiers, allowedSites, ruleCount, downloadedAt, converterVersion }

        init() {}

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            identifiers = try c.decodeIfPresent([String].self, forKey: .identifiers) ?? []
            allowedSites = try c.decodeIfPresent([String].self, forKey: .allowedSites) ?? []
            ruleCount = try c.decodeIfPresent(Int.self, forKey: .ruleCount) ?? 0
            downloadedAt = try c.decodeIfPresent(Date.self, forKey: .downloadedAt)
            converterVersion = try c.decodeIfPresent(Int.self, forKey: .converterVersion) ?? 0
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(identifiers, forKey: .identifiers)
            try c.encode(allowedSites, forKey: .allowedSites)
            try c.encode(ruleCount, forKey: .ruleCount)
            try c.encodeIfPresent(downloadedAt, forKey: .downloadedAt)
            try c.encode(converterVersion, forKey: .converterVersion)
        }
    }

    struct Status: Encodable {
        struct List: Encodable {
            var id: String
            var name: String
            var url: URL
        }

        var isEnabled: Bool
        /// off, loading, ready or failed.
        var state: String
        var ruleCount: Int
        var listsUpdatedAt: Date?
        var lists: [List]
        /// The site of the page you're looking at.
        var site: String?
        var isBlockingOnSite: Bool?
        /// About how many requests were blocked on the current page; an estimate.
        var blockedOnPage: Int?
        var allowedSites: [String]
        var error: String?
    }
}

/// Passes the counting script's messages on. Holds the feature weakly: the controller keeps its handlers.
@MainActor
private final class CountingHandler: NSObject, WKScriptMessageHandler {
    weak var feature: AdBlockFeature?

    init(feature: AdBlockFeature) {
        self.feature = feature
    }

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { feature?.received(message) }
    }
}
