import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Rejects cookie consent banners with DuckDuckGo Autoconsent (MPL-2.0, bundled with its license).
/// The script runs in its own content world, in every frame, so pages can't see or tamper with it.
/// A few consent tools can only be answered through their own page API: for those Autoconsent asks,
/// through a message handler only its world can reach, to run one of its fixed snippets in the page.
@MainActor
public final class CookieBannersFeature: BrowserFeature {
    public let id = "cookie-banners"
    public let displayName = String(localized: "Cookie banners")
    public let summary = String(localized: "Rejects cookie banners for you, with DuckDuckGo Autoconsent.")
    public let isEnabledByDefault = true
    public let commands = CookieBannerCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(CookieBannerCommands.descriptors.map(\.id))

    static let world = WKContentWorld.world(name: "koru.cookie-banners")
    static let handlerName = "koruCookieBanners"

    private weak var host: (any FeatureHost)?
    private var sites = FeatureSites(in: FileManager.default.temporaryDirectory.appendingPathComponent("koru-cookie-banners", isDirectory: true))
    private var activity = CookieBannerActivity()
    /// Banners handled on the page each web view shows, for the number by the address.
    private var pageCounts: [ObjectIdentifier: CookieBannerPageCount] = [:]
    private lazy var messages = CookieBannerMessages(feature: self)

    private lazy var engine: String? = Bundle.module.url(forResource: "autoconsent", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    /// Loaded off the main thread once; every frame then asks for its own share (CookieBannerRules).
    lazy var rules: Task<CookieBannerRules?, Never> = Task.detached(priority: .userInitiated) {
        guard let url = Bundle.module.url(forResource: "autoconsent-rules", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? CookieBannerRules(data: data)
    }

    /// "19.1.0", from the bundle's first line.
    private lazy var engineVersion: String? = engine.flatMap { source in
        guard let range = source.prefix(200).range(of: #"Autoconsent [0-9.]+"#, options: .regularExpression) else { return nil }
        return String(source[range].dropFirst("Autoconsent ".count))
    }

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
        sites = FeatureSites(in: host.storageDirectory(featureID: id))
    }

    public func install(in content: FeaturePageContent) {
        guard let engine else { return }
        _ = rules
        content.addScriptMessageHandler(messages, contentWorld: Self.world, name: Self.handlerName)
        let script = WKUserScript(
            source: CookieBannerScript.settings(skipping: sites.list) + engine,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false,
            in: Self.world
        )
        content.addUserScript(script)
        content.addUserScript(WKUserScript(source: pageScript, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: Self.world))
    }

    /// Tells the feature a new page starts, also on sites left alone and on pages back from the cache.
    private var pageScript: String {
        """
        (() => {
          const post = () => webkit.messageHandlers.\(Self.handlerName).postMessage({ type: "page" }).catch(() => {});
          post();
          addEventListener("pageshow", (event) => { if (event.persisted) post(); });
        })();
        """
    }

    func record(_ report: CookieBannerReport) {
        guard isOn else { return }
        activity.record(report)
    }

    /// A new page in the main frame: its count starts again.
    func pageStarted(in webView: WKWebView) {
        pageCounts[ObjectIdentifier(webView)] = nil
        host?.setBadge(nil, featureID: id, for: webView)
    }

    /// Counts a banner handled on the page `webView` shows. Kept in memory only.
    func count(_ report: CookieBannerReport, in webView: WKWebView) {
        guard isOn else { return }
        let key = ObjectIdentifier(webView)
        var page = pageCounts[key] ?? CookieBannerPageCount()
        guard page.record(report) else { return }
        pageCounts[key] = page
        if pageCounts.count > 64 { pageCounts = [key: page] }
        let count = page.count
        host?.setBadge(PageBadge(
            symbol: "hand.raised.slash",
            count: count,
            help: String(localized: "\(count) cookie banners rejected or hidden on this page")
        ), featureID: id, for: webView)
    }

    // MARK: Commands

    /// Agents get the status without `recent`: that list holds the sites of every profile, so it
    /// would tell an agent where the user has been (AGT3-1).
    public func run(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        guard source.isAgent, invocation.id == .cookieBannersStatus else { return try await run(invocation) }
        var forAgent = status
        forAgent.recent = []
        return try .json(forAgent)
    }

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .cookieBannersStatus:
            return try .json(status)
        case .cookieBannersToggleForSite:
            let site = try FeatureSites.site(of: invocation, host: host)
            let reject = invocation.boolean("enabled") ?? sites.contains(site)
            sites.set(site, !reject)
            if isOn { FeatureSites.apply(to: site, host: host) }
            return CommandResult(reject ? "Cookie banners are rejected on \(site)." : "Cookie banners are left alone on \(site).")
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    private var isOn: Bool { host?.isEnabled(featureID: id) ?? false }

    private var status: Status {
        let site = host?.currentURL.flatMap(AdBlockSites.site(for:))
        return Status(
            isEnabled: isOn,
            engine: engineVersion.map { "DuckDuckGo Autoconsent \($0)" } ?? "missing",
            site: site,
            isRejectingOnSite: site.map { isOn && !sites.contains($0) },
            lastOnSite: site.flatMap(activity.latest(for:)),
            handledOnPage: isOn && site != nil ? host?.pageBadge(featureID: id)?.count ?? 0 : nil,
            handledSinceLaunch: activity.handledCount,
            recent: Array(activity.entries.prefix(20)),
            skippedSites: sites.list.allowed
        )
    }

    struct Status: Encodable {
        var isEnabled: Bool
        var engine: String
        /// The site of the page you're looking at.
        var site: String?
        var isRejectingOnSite: Bool?
        var lastOnSite: CookieBannerActivity.Entry?
        /// Banners rejected or hidden on the page you're looking at, since it loaded.
        var handledOnPage: Int?
        /// Banners rejected or hidden since launch.
        var handledSinceLaunch: Int
        /// Newest first.
        var recent: [CookieBannerActivity.Entry]
        /// Sites left alone, with their subdomains.
        var skippedSites: [String]
    }
}

/// Receives Autoconsent's messages. Only scripts in the feature's own content world can post here.
@MainActor
final class CookieBannerMessages: NSObject, WKScriptMessageHandlerWithReply {
    private weak var feature: CookieBannersFeature?

    init(feature: CookieBannersFeature) {
        self.feature = feature
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage,
        replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void
    ) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else {
            return replyHandler(nil, "Unexpected message.")
        }
        if type == "rules" {
            // The rules for this frame's address, filtered off the main thread.
            guard let url = body["url"] as? String, let rules = feature?.rules else { return replyHandler(nil, "No rules.") }
            let mainFrame = body["mainFrame"] as? Bool ?? message.frameInfo.isMainFrame
            Task.detached(priority: .userInitiated) {
                let json = await rules.value?.json(url: url, mainFrame: mainFrame)
                await MainActor.run { replyHandler(json, json == nil ? "No rules." : nil) }
            }
            return
        }
        if type == "eval" {
            // One of Autoconsent's fixed snippets, run in the page's own world of the frame that asked.
            guard let code = body["code"] as? String, let webView = message.webView else { return replyHandler(false, nil) }
            webView.evaluateJavaScript(code, in: message.frameInfo, in: .page) { result in
                if case .success(let value) = result, let value = value as? Bool {
                    replyHandler(value, nil)
                } else {
                    replyHandler(false, nil)
                }
            }
            return
        }
        if type == "page" {
            if message.frameInfo.isMainFrame, let webView = message.webView { feature?.pageStarted(in: webView) }
            return replyHandler(nil, nil)
        }
        guard let data = try? JSONSerialization.data(withJSONObject: body),
              let report = try? JSONDecoder().decode(CookieBannerReport.self, from: data) else { return replyHandler(nil, nil) }
        if let webView = message.webView { feature?.count(report, in: webView) }
        // A private window's banners are handled but never remembered: the list would keep the
        // sites visited there after the window closed (AGT3-1).
        if message.webView?.configuration.websiteDataStore.isPersistent != false { feature?.record(report) }
        replyHandler(nil, nil)
    }
}
