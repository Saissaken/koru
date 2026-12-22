import Foundation

// What Koru keeps about extensions besides the list of installed ones: the developer-mode
// switch, and the optional permissions you allowed, so you're not asked again after a restart.

/// Optional permissions and sites one extension was allowed in one profile.
public struct ExtensionGrants: Codable, Equatable, Sendable {
    /// API permissions, like "tabs".
    public var permissions: [String]
    /// Match patterns, like "https://*.example.com/*".
    public var sites: [String]

    public init(permissions: [String] = [], sites: [String] = []) {
        self.permissions = Array(Set(permissions)).sorted()
        self.sites = Array(Set(sites)).sorted()
    }

    public var isEmpty: Bool { permissions.isEmpty && sites.isEmpty }
}

/// Stored in the feature's folder as `Preferences.json`.
public struct ExtensionPreferences: Codable, Equatable, Sendable {
    /// Folders and zips may be installed. They carry no signature, so anything could be in them.
    public var developerMode = false
    /// What you allowed, by profile id, then by extension id.
    public private(set) var allowed: [String: [String: ExtensionGrants]] = [:]
    /// Site access you chose, by extension id. Missing: every site it asks for.
    public fileprivate(set) var siteAccess: [String: ExtensionSiteAccess] = [:]
    /// When Koru last asked the Chrome Web Store for newer versions.
    public var lastUpdateCheck: Date?

    public init(developerMode: Bool = false) { self.developerMode = developerMode }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        developerMode = try container.decodeIfPresent(Bool.self, forKey: .developerMode) ?? false
        allowed = try container.decodeIfPresent([String: [String: ExtensionGrants]].self, forKey: .allowed) ?? [:]
        siteAccess = try container.decodeIfPresent([String: ExtensionSiteAccess].self, forKey: .siteAccess) ?? [:]
        lastUpdateCheck = try container.decodeIfPresent(Date.self, forKey: .lastUpdateCheck)
    }

    private enum CodingKeys: String, CodingKey { case developerMode, allowed, siteAccess, lastUpdateCheck }

    public func grants(of extensionID: String, in profileID: UUID) -> ExtensionGrants {
        allowed[profileID.uuidString]?[extensionID] ?? ExtensionGrants()
    }

    /// Remembers what an extension is allowed now. Returns whether anything changed, to save only then.
    @discardableResult
    public mutating func remember(_ grants: ExtensionGrants, of extensionID: String, in profileID: UUID) -> Bool {
        let key = profileID.uuidString
        guard self.grants(of: extensionID, in: profileID) != grants else { return false }
        var profile = allowed[key] ?? [:]
        profile[extensionID] = grants.isEmpty ? nil : grants
        allowed[key] = profile.isEmpty ? nil : profile
        return true
    }

    /// Forgets what an extension was allowed, in every profile, when it's removed.
    public mutating func forget(_ extensionID: String) {
        siteAccess[extensionID] = nil
        for key in Array(allowed.keys) {
            allowed[key]?[extensionID] = nil
            if allowed[key]?.isEmpty == true { allowed[key] = nil }
        }
    }

    /// Whether a day has passed since the last update check, or there was none.
    public func updateCheckIsDue(at date: Date) -> Bool {
        guard let lastUpdateCheck else { return true }
        return date.timeIntervalSince(lastUpdateCheck) >= ChromeWebStore.updateInterval || date < lastUpdateCheck
    }

    /// Refuses an unsigned package while developer mode is off. A .crx is signed; a folder (`data` nil) or a zip isn't.
    public func checkSigned(_ data: Data?) throws {
        guard !developerMode else { return }
        if let data, CRXPackage.isCRX(data) { return }
        throw ExtensionInstaller.Failure.needsDeveloperMode
    }
}

/// Which sites an extension may read and change, like Chrome's "Site access".
public enum ExtensionSiteAccess: Codable, Hashable, Sendable {
    /// Every site its manifest asks for. The default.
    case allSites
    /// None until you use it on a page (its popup or a shortcut); then that site, for an hour.
    case onClick
    /// Only these sites (host names), where its manifest asks for them.
    case sites([String])

    /// How long a site stays open to an extension that runs on click.
    public static let onClickDuration: TimeInterval = 60 * 60

    /// Reads `all`, `click` or `sites` with the sites for the last one (links or host names,
    /// separated by commas or spaces). Nil when it isn't one of them, or `sites` has none.
    public init?(_ text: String, sites: String? = nil) {
        switch text.trimmingCharacters(in: .whitespaces).lowercased() {
        case "all", "all sites", "allsites": self = .allSites
        case "click", "on click", "onclick": self = .onClick
        case "sites", "some sites", "specific sites":
            let hosts = Self.hosts(in: sites ?? "")
            guard !hosts.isEmpty else { return nil }
            self = .sites(hosts)
        default: return nil
        }
    }

    /// Host names from text like "example.com, https://news.site/page": lowercased, without `www.`, sorted, once each.
    public static func hosts(in text: String) -> [String] {
        let parts = text.split { $0 == "," || $0 == " " || $0 == "\n" }.map(String.init)
        var hosts: Set<String> = []
        for part in parts {
            let link = part.contains("://") ? part : "https://\(part)"
            guard var host = URL(string: link)?.host?.lowercased(), !host.isEmpty, !host.contains("*") else { continue }
            if host.hasPrefix("www.") { host.removeFirst(4) }
            hosts.insert(host)
        }
        return hosts.sorted()
    }

    /// In a sentence, for Settings and `extensions.list`.
    public var summary: String {
        switch self {
        case .allSites: "On every site it asks for."
        case .onClick: "Only when you use it on a page."
        case .sites(let hosts): "Only on \(hosts.joined(separator: ", "))."
        }
    }
}

extension ExtensionPreferences {
    /// Which sites an extension may reach. Every site it asks for unless you chose otherwise.
    public func siteAccess(of extensionID: String) -> ExtensionSiteAccess {
        siteAccess[extensionID] ?? .allSites
    }

    public mutating func setSiteAccess(_ access: ExtensionSiteAccess, of extensionID: String) {
        siteAccess[extensionID] = access == .allSites ? nil : access
    }
}
