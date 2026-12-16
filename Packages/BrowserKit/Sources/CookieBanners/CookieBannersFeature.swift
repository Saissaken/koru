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
    public let commandIDs: Set<CommandID> = [.cookieBannersToggleForSite, .cookieBannersStatus]

    static let world = WKContentWorld.world(name: "koru.cookie-banners")
    static let handlerName = "koruCookieBanners"

    private weak var host: (any FeatureHost)?
    private var sites = AdBlockSites()
    private var activity = CookieBannerActivity()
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
        if let data = try? Data(contentsOf: sitesURL), let stored = try? JSONDecoder().decode(AdBlockSites.self, from: data) {
            sites = stored
        }
    }

    public func install(in controller: WKUserContentController) async {
        guard let engine else { return }
        _ = rules
        controller.addScriptMessageHandler(messages, contentWorld: Self.world, name: Self.handlerName)
        let script = WKUserScript(
            source: CookieBannerScript.settings(skipping: sites) + engine,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false,
            in: Self.world
        )
        controller.addUserScript(script)
    }

    func record(_ report: CookieBannerReport) {
        guard host?.isEnabled(featureID: id) ?? false else { return }
        activity.record(report)
    }

    // MARK: Commands

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .cookieBannersStatus:
            return try .json(status)
        case .cookieBannersToggleForSite:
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
            let reject = invocation.boolean("enabled") ?? sites.isAllowed(site)
            sites.setAllowed(site, !reject)
            save()
            if isOn {
                host?.reinstallFeatures()
                if let url = host?.currentURL, let current = AdBlockSites.site(for: url), current == site || current.hasSuffix("." + site) {
                    host?.reloadCurrentPage()
                }
            }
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
            isRejectingOnSite: site.map { isOn && !sites.isAllowed($0) },
            lastOnSite: site.flatMap(activity.latest(for:)),
            handledSinceLaunch: activity.handledCount,
            recent: Array(activity.entries.prefix(20)),
            skippedSites: sites.allowed
        )
    }

    struct Status: Encodable {
        var isEnabled: Bool
        var engine: String
        /// The site of the page you're looking at.
        var site: String?
        var isRejectingOnSite: Bool?
        var lastOnSite: CookieBannerActivity.Entry?
        /// Banners rejected or hidden since launch.
        var handledSinceLaunch: Int
        /// Newest first.
        var recent: [CookieBannerActivity.Entry]
        /// Sites left alone, with their subdomains.
        var skippedSites: [String]
    }

    // MARK: Storage

    private var sitesURL: URL {
        (host?.storageDirectory(featureID: id) ?? FileManager.default.temporaryDirectory.appendingPathComponent("koru-cookie-banners", isDirectory: true))
            .appendingPathComponent("Sites.json")
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: sitesURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? encoder.encode(sites).write(to: sitesURL, options: .atomic)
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
        if let data = try? JSONSerialization.data(withJSONObject: body),
           let report = try? JSONDecoder().decode(CookieBannerReport.self, from: data) {
            feature?.record(report)
        }
        replyHandler(nil, nil)
    }
}
