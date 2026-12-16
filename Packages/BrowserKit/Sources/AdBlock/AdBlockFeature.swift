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
    public let commandIDs: Set<CommandID> = [.adblockToggleForSite, .adblockStatus]

    /// Lists older than this are downloaded again at launch.
    static let refreshInterval: TimeInterval = 4 * 24 * 60 * 60
    static let identifierPrefix = "koru.adblock."

    private let sources: [FilterListSource]
    private weak var host: (any FeatureHost)?
    private var sites = AdBlockSites()
    private var compiled: [WKContentRuleList] = []
    private var state = State()
    /// Converted lists, kept so a site change only needs a compile, not a conversion.
    private var converted: [FilterListConverter.Output]?
    private var build: Task<Void, Never>?

    public init(sources: [FilterListSource] = FilterListSource.builtIn) {
        self.sources = sources
    }

    public func attach(to host: any FeatureHost) {
        self.host = host
        if let data = try? Data(contentsOf: sitesURL), let stored = try? JSONDecoder().decode(AdBlockSites.self, from: data) {
            sites = stored
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: stateURL), let stored = try? decoder.decode(State.self, from: data) {
            state = stored
            state.phase = .loading
        }
    }

    public func install(in controller: WKUserContentController) async {
        for list in compiled { controller.add(list) }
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
        if reason == .launch, converted == nil, await restoreCompiled() {
            // Rules from the last run are ready. Refresh the lists in the background when they're old.
            if let downloaded = state.downloadedAt, Date().timeIntervalSince(downloaded) < Self.refreshInterval { return }
            await refreshLists(forceDownload: true)
            return
        }
        if reason == .sitesChanged, converted != nil {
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
        compiled = lists
        state.phase = .ready
        host?.reinstallFeatures()
        return true
    }

    /// Reads the lists from disk, downloading the ones missing or old, then converts and compiles them.
    private func refreshLists(forceDownload: Bool) async {
        state.phase = .loading
        var texts: [String] = []
        var downloaded = state.downloadedAt
        for source in sources {
            let file = directory.appendingPathComponent("\(source.id).txt")
            let cached = try? String(contentsOf: file, encoding: .utf8)
            if !forceDownload, let cached, let date = state.downloadedAt, Date().timeIntervalSince(date) < Self.refreshInterval {
                texts.append(cached)
                continue
            }
            if let fresh = await Self.download(source) {
                try? fresh.write(to: file, atomically: true, encoding: .utf8)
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
        converted = await Task.detached(priority: .utility) {
            lists.map { FilterListConverter.convert($0) }
        }.value
        state.downloadedAt = downloaded
        await compileAndInstall()
    }

    /// Compiles the converted rules plus the allowed sites, and puts them in every profile.
    private func compileAndInstall() async {
        guard let converted else { return }
        state.phase = .loading
        let blocking = converted.flatMap(\.blocking)
        var tail = converted.flatMap(\.exceptions)
        let allow = ContentBlockerJSON.allowRule(for: sites.allowed).map { [$0] } ?? []

        // Exceptions are repeated in every list; if WebKit refuses them, blocking still works without them.
        if !tail.isEmpty, await Self.compile(tail + allow, identifier: Self.identifierPrefix + "check") == nil {
            tail = []
        }
        await Self.remove(Self.identifierPrefix + "check")
        tail += allow

        var lists: [(String, WKContentRuleList)] = []
        let size = 40_000
        for (index, start) in stride(from: 0, to: blocking.count, by: size).enumerated() {
            let chunk = Array(blocking[start..<min(start + size, blocking.count)])
            lists += await Self.compileSplitting(chunk, tail: tail, identifier: Self.identifierPrefix + String(index))
        }
        let identifiers = lists.map(\.0)
        for stale in state.identifiers where !identifiers.contains(stale) { await Self.remove(stale) }

        compiled = lists.map(\.1)
        state.identifiers = identifiers
        state.allowedSites = sites.allowed
        state.converterVersion = FilterListConverter.version
        state.ruleCount = blocking.count
        state.phase = lists.isEmpty ? .failed : .ready
        if lists.isEmpty { state.error = "WebKit couldn't compile the filter lists." } else { state.error = nil }
        save(state, to: stateURL)
        host?.reinstallFeatures()
    }

    /// Compiles a chunk. If WebKit refuses it, one rule is bad: halves are tried until the bad part is small
    /// enough to drop, so one odd filter never turns blocking off.
    private static func compileSplitting(_ rules: [ContentBlockerRule], tail: [ContentBlockerRule], identifier: String) async -> [(String, WKContentRuleList)] {
        guard !rules.isEmpty else { return [] }
        if let list = await compile(rules + tail, identifier: identifier) { return [(identifier, list)] }
        guard rules.count > 500 else { return [] }
        let half = rules.count / 2
        return await compileSplitting(Array(rules[..<half]), tail: tail, identifier: identifier + "a")
            + compileSplitting(Array(rules[half...]), tail: tail, identifier: identifier + "b")
    }

    // MARK: WebKit and network

    /// Lets WebKit's rule list cross the continuation; WebKit calls back on the main thread.
    private struct Box: @unchecked Sendable {
        let list: WKContentRuleList?
    }

    private static func compile(_ rules: [ContentBlockerRule], identifier: String) async -> WKContentRuleList? {
        // Encoding 40,000 rules takes a moment; keep it off the main thread.
        let json = await Task.detached(priority: .utility) { ContentBlockerJSON.encode(rules) }.value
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

    private func save(_ value: some Encodable, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? encoder.encode(value).write(to: url, options: .atomic)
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
        var allowedSites: [String]
        var error: String?
    }
}
