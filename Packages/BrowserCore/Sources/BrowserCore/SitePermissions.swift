import Foundation

// What each website may use: the camera, the microphone, your location, notifications, screen
// sharing, pop-up windows, sound that plays by itself, JavaScript and clean links.
// Decided once per site and profile, remembered in Profiles/<id>/Permissions.json, and changed
// from the prompt, Settings › Websites, the site's info popover or `permissions.set`.

/// Something a website has to ask for.
public enum SitePermission: String, CaseIterable, Codable, Sendable, Identifiable {
    case camera
    case microphone
    case location
    case notifications
    case screenSharing = "screen-sharing"
    case popups
    case autoplay
    case javascript
    /// Tracking parameters come off links to the site (`LinkTracking`). On until turned off.
    case cleanLinks = "clean-links"

    public var id: String { rawValue }

    /// Whether a site has to ask for it. Pop-ups, autoplay, JavaScript and clean links are never
    /// asked: without a choice they follow the default rule (see `SitePolicy`), so "ask" reads as "default" for them.
    public var asks: Bool {
        switch self {
        case .camera, .microphone, .location, .notifications, .screenSharing: true
        case .popups, .autoplay, .javascript, .cleanLinks: false
        }
    }

    /// Allowed unless the site is blocked, so there are only two choices: Allow (nothing stored)
    /// and Block. JavaScript runs and links are cleaned everywhere until you turn it off for a site.
    public var isAllowedByDefault: Bool { self == .javascript || self == .cleanLinks }

    /// Asked for without a click, it waits behind a small icon by the address instead of a
    /// prompt: sites often ask for these as soon as they load, before you know why.
    public var waitsQuietlyWithoutClick: Bool {
        switch self {
        case .location, .notifications: true
        case .camera, .microphone, .screenSharing, .popups, .autoplay, .javascript, .cleanLinks: false
        }
    }

    /// SF Symbol for lists and prompts.
    public var symbol: String {
        switch self {
        case .camera: "video.fill"
        case .microphone: "mic.fill"
        case .location: "location.fill"
        case .notifications: "bell.badge.fill"
        case .screenSharing: "rectangle.on.rectangle"
        case .popups: "macwindow.on.rectangle"
        case .autoplay: "play.rectangle.fill"
        case .javascript: "curlybraces"
        case .cleanLinks: "link"
        }
    }
}

/// What happens when a site asks.
public enum PermissionDecision: String, CaseIterable, Codable, Sendable {
    /// Ask every time. The default, never stored.
    case ask
    case allow
    case deny
}

/// The remembered choices of one profile, by site.
public struct SitePermissionStore: Codable, Equatable, Sendable {
    /// Site (a lowercased host, with `:port` when it isn't the default one) → its choices.
    public private(set) var sites: [String: [String: PermissionDecision]] = [:]

    public init() {}

    /// The site a URL belongs to, or nil for pages that have none, like files and blank tabs.
    /// `www.` is kept: browsers treat it as a different site, and so do permissions.
    public static func site(of url: URL?) -> String? {
        guard let url, let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return nil }
        return site(host: url.host, port: url.port, scheme: scheme)
    }

    /// The site of a security origin, as WebKit gives it: host, port (0 when default) and scheme.
    public static func site(host: String?, port: Int?, scheme: String) -> String? {
        guard var host = host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        let defaultPort = scheme.lowercased() == "https" ? 443 : 80
        if let port, port != 0, port != defaultPort { return "\(host):\(port)" }
        return host
    }

    /// The site a page asking for a permission speaks for, or nil when it may not ask at all.
    /// Only HTTPS pages (and plain HTTP on this Mac, for developers) ask: the stored choice has no
    /// scheme, so a grant for https://bank.com would otherwise also reach http://bank.com, whose
    /// content anyone on the café Wi-Fi can rewrite.
    public static func requestingSite(host: String?, port: Int?, scheme: String) -> String? {
        switch scheme.lowercased() {
        case "https": return site(host: host, port: port, scheme: "https")
        case "http" where SiteAddress.isLocalHost(host): return site(host: host, port: port, scheme: "http")
        default: return nil
        }
    }

    /// Reads what a person typed for `permission`: its name, like `camera` or `pop-ups`.
    /// Spaces, dashes and underscores don't matter, nor does a final "s".
    public static func permission(named text: String) -> SitePermission? {
        func key(_ value: String) -> String {
            var key = value.lowercased().filter { !" -_".contains($0) }
            if key.hasSuffix("s") { key.removeLast() }
            return key
        }
        let typed = key(text)
        guard !typed.isEmpty else { return nil }
        return SitePermission.allCases.first { key($0.rawValue) == typed } ?? permissionAliases[typed]
    }

    /// Keys as `permission(named:)` reads them: "js" is "j" once its final "s" is dropped.
    private static let permissionAliases: [String: SitePermission] = [
        "screen": .screenSharing, "screenshare": .screenSharing, "sound": .autoplay, "j": .javascript, "script": .javascript,
        "tracking": .cleanLinks, "trackingparameter": .cleanLinks,
    ]

    /// Reads what a person typed: a host, an address, or the current site's name.
    public static func normalize(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withScheme = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        return site(of: URL(string: withScheme))
    }

    public func decision(_ permission: SitePermission, for site: String) -> PermissionDecision {
        sites[site]?[permission.rawValue] ?? .ask
    }

    /// Remembers a choice. `.ask` forgets it, and so does `.allow` for what is allowed by default.
    public mutating func set(_ permission: SitePermission, _ decision: PermissionDecision, for site: String) {
        var rules = sites[site] ?? [:]
        let isDefault = decision == .ask || (decision == .allow && permission.isAllowedByDefault)
        rules[permission.rawValue] = isDefault ? nil : decision
        sites[site] = rules.isEmpty ? nil : rules
    }

    /// Forgets every choice for a site.
    public mutating func reset(_ site: String) { sites[site] = nil }

    public mutating func removeAll() { sites = [:] }

    /// Sites with at least one choice, sorted.
    public var siteNames: [String] { sites.keys.sorted() }

    /// The site's remembered choices, in a stable order.
    public func rules(for site: String) -> [(permission: SitePermission, decision: PermissionDecision)] {
        SitePermission.allCases.compactMap { permission in
            let decision = decision(permission, for: site)
            return decision == .ask ? nil : (permission, decision)
        }
    }

    /// What the command bar's toggle does: allowed becomes blocked, anything else becomes allowed.
    /// What is allowed by default is allowed until blocked.
    public func toggled(_ permission: SitePermission, for site: String) -> PermissionDecision {
        let current = decision(permission, for: site)
        let allowed = current == .allow || (current == .ask && permission.isAllowedByDefault)
        return allowed ? .deny : .allow
    }

    /// Whether the site's pages may run their own scripts. Koru's own scripts still run.
    public func allowsJavaScript(on site: String) -> Bool {
        SitePolicy.allowsJavaScript(decision(.javascript, for: site))
    }

    /// Whether tracking parameters come off links to the site when they open or are copied.
    public func cleansLinks(on site: String) -> Bool {
        SitePolicy.cleansLinks(decision(.cleanLinks, for: site))
    }
}

/// What a page asked for, and where, for the prompt.
public struct PermissionRequest: Equatable, Sendable {
    public var site: String
    /// Camera and microphone come together when a page asks for both.
    public var permissions: [SitePermission]
    /// The page is on screen. A page in the background, like an agent's tab, is never prompted.
    public var isVisible: Bool
    /// The request comes from an embedded frame of another site, like a video call widget.
    public var isFromThirdPartyFrame: Bool
    /// You clicked or typed in the page just before it asked (see `UserActivation`).
    public var hasUserGesture: Bool

    public init(site: String, permissions: [SitePermission], isVisible: Bool, isFromThirdPartyFrame: Bool = false, hasUserGesture: Bool = true) {
        self.site = site
        self.permissions = permissions
        self.isVisible = isVisible
        self.isFromThirdPartyFrame = isFromThirdPartyFrame
        self.hasUserGesture = hasUserGesture
    }

    /// Asked without a click for things that wait quietly: an icon by the address, no prompt.
    public var isQuiet: Bool {
        !hasUserGesture && !permissions.isEmpty && permissions.allSatisfy(\.waitsQuietlyWithoutClick)
    }

    public enum Outcome: Equatable, Sendable {
        /// Already decided, no prompt.
        case decided(Bool)
        /// Show the prompt.
        case ask
        /// Wait behind an icon by the address until you click it, change the site's choice or leave.
        case quiet
    }

    /// Decides without a prompt when it can: a remembered choice wins; otherwise a page that
    /// isn't on screen is refused, so nothing pops up from a background or agent tab, and a
    /// request without a click for location or notifications waits quietly.
    public func outcome(in store: SitePermissionStore) -> Outcome {
        let decisions = permissions.map { store.decision($0, for: site) }
        if decisions.contains(.deny) { return .decided(false) }
        if !decisions.isEmpty, decisions.allSatisfy({ $0 == .allow }) { return .decided(true) }
        guard isVisible else { return .decided(false) }
        return isQuiet ? .quiet : .ask
    }
}

/// One site's choices, for `permissions.list`.
public struct SitePermissionInfo: Codable, Equatable, Sendable {
    public var site: String
    public var permissions: [String: PermissionDecision]

    public init(site: String, permissions: [String: PermissionDecision]) {
        self.site = site
        self.permissions = permissions
    }
}

extension SitePermissionStore {
    public var infos: [SitePermissionInfo] {
        siteNames.map { site in
            SitePermissionInfo(site: site, permissions: Dictionary(uniqueKeysWithValues: rules(for: site).map { ($0.permission.rawValue, $0.decision) }))
        }
    }
}

/// What a page may do by itself, from the site's choice, applied when a page loads.
public enum SitePolicy {
    /// Media that starts without a click. WebKit's per-page autoplay rule.
    public enum Autoplay: Int, Equatable, Sendable {
        /// Matches `_WKWebsiteAutoplayPolicy`.
        case allow = 1
        /// Video plays by itself muted; sound waits for a click. The default.
        case allowWithoutSound = 2
        /// Nothing plays until you click.
        case deny = 3
    }

    /// Windows a page opens with a script (`window.open`). Matches `_WKWebsitePopUpPolicy`.
    public enum PopUps: Int, Equatable, Sendable {
        /// Only right after a click. The default.
        case `default` = 0
        /// Also later or without a click, like a sign-in window after a slow `fetch`.
        case allow = 1
        /// Never, not even after a click. Clicked links that open a new tab still do.
        case block = 2
    }

    public static func autoplay(_ decision: PermissionDecision) -> Autoplay {
        switch decision {
        case .ask: .allowWithoutSound
        case .allow: .allow
        case .deny: .deny
        }
    }

    public static func popUps(_ decision: PermissionDecision) -> PopUps {
        switch decision {
        case .ask: .default
        case .allow: .allow
        case .deny: .block
        }
    }

    /// Whether the page's own scripts run. Blocked only when the site is set to Block.
    public static func allowsJavaScript(_ decision: PermissionDecision) -> Bool {
        decision != .deny
    }

    /// Whether links to the site lose their tracking parameters. Off only when the site is set to Block.
    public static func cleansLinks(_ decision: PermissionDecision) -> Bool {
        decision != .deny
    }

    /// Whether a new window the page asked for may open. `clickedLink`: a target=_blank link the
    /// person clicked, which is a link, not a pop-up.
    public static func opensWindow(_ decision: PermissionDecision, clickedLink: Bool) -> Bool {
        clickedLink || popUps(decision) != .block
    }

    /// Whether a page may show the screen picker. A page nobody sees never does, even when allowed:
    /// macOS's picker would appear over an agent's work. The picker itself still asks which
    /// screen or window, so "allow" and "ask" both show it.
    public static func mayShareScreen(_ decision: PermissionDecision, isVisible: Bool) -> Bool {
        isVisible && decision != .deny
    }
}
