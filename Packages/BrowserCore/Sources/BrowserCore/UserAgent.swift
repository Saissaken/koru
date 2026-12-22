import Foundation

// Which browser Koru tells sites it is. Koru runs on the system WebKit, so by default it
// presents as the Safari that ships with this macOS. Some sites only let "Chrome" in; for
// those, Koru can present as the latest Chrome or Firefox, everywhere or on chosen sites.

/// A browser Koru can present as.
public enum BrowserIdentity: String, Codable, Sendable, CaseIterable, Identifiable {
    case safari, chrome, firefox, edge

    public var id: String { rawValue }

    /// English; the UI translates it.
    public var displayName: String {
        switch self {
        case .safari: "Safari"
        case .chrome: "Chrome"
        case .firefox: "Firefox"
        case .edge: "Edge"
        }
    }
}

/// Builds user agent strings. No network: versions come from the system and the calendar.
public enum UserAgent {
    /// What every browser on a Mac reports as the OS since Safari froze it.
    static let frozenMacOS = "Intel Mac OS X 10_15_7"

    /// WebKit's own prefix for Safari on a Mac.
    public static let webKitPrefix = "Mozilla/5.0 (Macintosh; \(frozenMacOS)) AppleWebKit/605.1.15 (KHTML, like Gecko)"

    /// The Safari version that ships with a macOS version: Safari 26 on macOS 26, Safari 18 on
    /// macOS 15, 17 on 14, 16 on 13. `installed` (Safari's own bundle version), when known, wins.
    public static func safariVersion(macOS: OperatingSystemVersion, installed: String? = nil) -> String {
        if let installed = installed?.trimmingCharacters(in: .whitespaces), isVersion(installed) {
            return installed
        }
        let major = macOS.majorVersion >= 26 ? macOS.majorVersion : macOS.majorVersion + 3
        return "\(major).\(macOS.minorVersion)"
    }

    /// The part WebKit appends after its prefix: `Version/26.2 Safari/605.1.15`.
    public static func safariApplicationName(version: String) -> String {
        "Version/\(version) Safari/605.1.15"
    }

    public static func safari(version: String) -> String {
        "\(webKitPrefix) \(safariApplicationName(version: version))"
    }

    /// Chrome's reduced user agent, which carries only the major version.
    public static func chrome(major: Int) -> String {
        "Mozilla/5.0 (Macintosh; \(frozenMacOS)) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/\(major).0.0.0 Safari/537.36"
    }

    /// Edge is Chrome with its own token; it ships with Chrome's major version.
    public static func edge(major: Int) -> String {
        "\(chrome(major: major)) Edg/\(major).0.0.0"
    }

    public static func firefox(major: Int) -> String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:\(major).0) Gecko/20100101 Firefox/\(major).0"
    }

    /// Chrome and Firefox ship a new major version every four weeks. Counting from a known
    /// release keeps the version current without asking any server. Rounds down, so it
    /// never claims a version that isn't out yet.
    public static func chromeMajor(on date: Date) -> Int { major(from: chromeAnchor, on: date) }
    public static func firefoxMajor(on date: Date) -> Int { major(from: firefoxAnchor, on: date) }

    /// Chrome 144 reached stable on 13 January 2026, after the longer holiday gap.
    static let chromeAnchor = Anchor(major: 144, date: Date(timeIntervalSince1970: 1_768_262_400))
    /// Firefox 147 reached release on 13 January 2026.
    static let firefoxAnchor = Anchor(major: 147, date: Date(timeIntervalSince1970: 1_768_262_400))

    struct Anchor {
        var major: Int
        var date: Date
    }

    static func major(from anchor: Anchor, on date: Date) -> Int {
        let days = date.timeIntervalSince(anchor.date) / 86_400
        guard days > 0 else { return anchor.major }
        return anchor.major + Int(days / 28)
    }

    /// The full user agent for an identity.
    public static func string(for identity: BrowserIdentity, safariVersion: String, on date: Date = Date()) -> String {
        switch identity {
        case .safari: safari(version: safariVersion)
        case .chrome: chrome(major: chromeMajor(on: date))
        case .firefox: firefox(major: firefoxMajor(on: date))
        case .edge: edge(major: chromeMajor(on: date))
        }
    }

    private static func isVersion(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return (1...3).contains(parts.count) && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
    }
}

/// The identity to use for each site: a default plus per-site choices.
/// A choice for `example.com` also covers `www.example.com` and `mail.example.com`.
public struct UserAgentRules: Codable, Hashable, Sendable {
    public var defaultIdentity: BrowserIdentity
    /// Site (lowercase host without "www.") → identity.
    public private(set) var sites: [String: BrowserIdentity]

    public init(defaultIdentity: BrowserIdentity = .safari, sites: [String: BrowserIdentity] = [:]) {
        self.defaultIdentity = defaultIdentity
        self.sites = [:]
        for (site, identity) in sites { set(identity, for: site) }
    }

    /// Sets or, with nil, removes the choice for a site. Returns the stored site, nil if it isn't one.
    @discardableResult
    public mutating func set(_ identity: BrowserIdentity?, for site: String) -> String? {
        guard let normalized = AdBlockSites.normalize(site) else { return nil }
        sites[normalized] = identity
        return normalized
    }

    /// The most specific site rule that covers this address, else the default. Sign-in and
    /// bot-check pages stay Safari unless a rule names that exact host: a Chrome user agent on
    /// WebKit doesn't match the rest of what the engine sends, and Google, Microsoft and
    /// Cloudflare refuse or loop on browsers that don't add up.
    public func identity(for url: URL?) -> BrowserIdentity {
        guard let url, let site = AdBlockSites.site(for: url) else { return defaultIdentity }
        if let rule = rule(for: site), rule.site == site || !Self.isSignIn(site) { return rule.identity }
        return Self.isSignIn(site) ? .safari : defaultIdentity
    }

    /// Hosts where presenting as another browser breaks signing in or a bot check.
    public static let signInHosts: Set<String> = [
        "accounts.google.com", "accounts.youtube.com",
        "login.microsoftonline.com", "login.live.com", "login.microsoft.com",
        "appleid.apple.com", "idmsa.apple.com",
        "challenges.cloudflare.com",
    ]

    /// Whether a site is one of `signInHosts` or a subdomain of one.
    public static func isSignIn(_ site: String) -> Bool {
        signInHosts.contains { site == $0 || site.hasSuffix("." + $0) }
    }

    /// The site rule that covers a host, if any: the host itself or a parent domain.
    public func rule(for site: String) -> (site: String, identity: BrowserIdentity)? {
        var candidate = Substring(site)
        while true {
            if let identity = sites[String(candidate)] { return (String(candidate), identity) }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = candidate[candidate.index(after: dot)...]
            guard candidate.contains(".") else { return nil }
        }
    }
}
