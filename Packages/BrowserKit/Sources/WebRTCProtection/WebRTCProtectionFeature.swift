import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// Keeps WebRTC from showing your IP address, also past a VPN. Every RTCPeerConnection a page makes
/// is relay-only: it connects only through the site's TURN servers, so no STUN request and no local
/// or other-network address reaches the site. Calls on Meet, Teams and other sites with TURN servers
/// keep working. A site without them can't connect: the page gets a badge, and "Allow WebRTC on This
/// Site" (`webRTC.allowForSite`) lets it make direct connections again.
///
/// The script has to run in the page's own world to change the page's RTCPeerConnection. It only
/// reports to a handler that sets the badge, so a page that fakes reports can only show a badge.
@MainActor
public final class WebRTCProtectionFeature: BrowserFeature {
    public let id = "webrtc-protection"
    public let displayName = String(localized: "WebRTC IP protection")
    public let summary = String(localized: "Calls and other WebRTC connections can't show your IP address, even with a VPN.")
    public let isEnabledByDefault = true
    public let commands = WebRTCCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(WebRTCCommands.descriptors.map(\.id))

    /// Random for each launch, so a page can't look for it to tell that you use Koru (WEB3-1).
    static let handlerName = PageScriptName.random()

    private weak var host: (any FeatureHost)?
    private var sites = FeatureSites(in: FileManager.default.temporaryDirectory.appendingPathComponent("koru-webrtc", isDirectory: true))
    private lazy var messages = WebRTCMessages(feature: self)
    /// Connections that couldn't connect while protected, per tab, on the page it shows now.
    private var blocked: [ObjectIdentifier: Int] = [:]

    private lazy var engine: String? = Bundle.module.url(forResource: "webrtc-protection", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    public init() {}

    public func attach(to host: any FeatureHost) {
        self.host = host
        sites = FeatureSites(in: host.storageDirectory(featureID: id))
    }

    public func install(in content: FeaturePageContent) {
        guard let engine else { return }
        content.add(messages, contentWorld: .page, name: Self.handlerName)
        content.addUserScript(WKUserScript(
            // One function, so the page can't read the allowed sites.
            source: "(() => {\n" + WebRTCProtectionScript.handler(named: Self.handlerName)
                + WebRTCProtectionScript.settings(allowing: sites.list) + engine + "\n})();\n",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false,
            in: .page
        ))
    }

    fileprivate func received(_ message: WKScriptMessage) {
        guard let webView = message.webView, let type = (message.body as? [String: Any])?["type"] as? String else { return }
        let key = ObjectIdentifier(webView)
        switch type {
        case "page" where message.frameInfo.isMainFrame:
            blocked[key] = nil
            host?.setBadge(nil, featureID: id, for: webView)
        case "blocked":
            guard isOn else { return }
            let count = (blocked[key] ?? 0) + 1
            blocked[key] = count
            if blocked.count > 64 { blocked = blocked.filter { $0.key == key } }
            host?.setBadge(PageBadge(
                symbol: "network.badge.shield.half.filled",
                count: count,
                help: String(localized: "WebRTC IP protection stopped a direct connection. If a call doesn't work, run Allow WebRTC on This Site.")
            ), featureID: id, for: webView)
        default:
            break
        }
    }

    // MARK: Commands

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .webRTCStatus:
            return try .json(status)
        case .webRTCAllowForSite:
            let site = try FeatureSites.site(of: invocation, host: host)
            let allow = invocation.boolean("enabled") ?? !sites.contains(site)
            sites.set(site, allow)
            if isOn { FeatureSites.apply(to: site, host: host) }
            return CommandResult(allow
                ? "\(site) can make direct WebRTC connections, which can show your IP address."
                : "WebRTC on \(site) goes through relays only, so it can't show your IP address.")
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    private var isOn: Bool { host?.isEnabled(featureID: id) ?? false }

    private var status: Status {
        let site = host?.currentURL.flatMap(AdBlockSites.site(for:))
        return Status(
            isEnabled: isOn,
            site: site,
            isProtectingSite: site.map { isOn && !sites.contains($0) },
            allowedSites: sites.list.allowed
        )
    }

    struct Status: Encodable {
        var isEnabled: Bool
        /// The site of the page you're looking at.
        var site: String?
        var isProtectingSite: Bool?
        /// Sites that may make direct connections, with their subdomains.
        var allowedSites: [String]
    }
}

/// Receives the page script's reports. Weak, so the controller doesn't keep the feature alive.
@MainActor
private final class WebRTCMessages: NSObject, WKScriptMessageHandler {
    private weak var feature: WebRTCProtectionFeature?

    init(feature: WebRTCProtectionFeature) {
        self.feature = feature
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        feature?.received(message)
    }
}
