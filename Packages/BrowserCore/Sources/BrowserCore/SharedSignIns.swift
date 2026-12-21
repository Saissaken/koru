import Foundation

/// A site whose sign-in is copied from one of your profiles into the agent profile.
public struct SharedSignIn: Codable, Hashable, Sendable, Identifiable {
    /// Lowercase host without "www.". Also covers its subdomains.
    public var site: String
    /// The profile the cookies are copied from.
    public var profileID: Profile.ID

    public var id: String { site }

    public init(site: String, profileID: Profile.ID) {
        self.site = site
        self.profileID = profileID
    }
}

/// The sites whose sign-ins agents may use. Nothing is shared until the user adds a site.
/// Stored as SharedSignIns.json next to Profiles.json. Holds sites only, never cookies.
public struct SharedSignIns: Codable, Hashable, Sendable {
    /// Sorted by site, one entry per site.
    public private(set) var sites: [SharedSignIn]

    public init(sites: [SharedSignIn] = []) {
        var bySite: [String: SharedSignIn] = [:]
        for entry in sites {
            guard let site = Self.normalize(entry.site) else { continue }
            bySite[site] = SharedSignIn(site: site, profileID: entry.profileID)
        }
        self.sites = bySite.values.sorted { $0.site < $1.site }
    }

    private enum CodingKeys: String, CodingKey { case sites }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(sites: (try? c.decodeIfPresent([SharedSignIn].self, forKey: .sites)) ?? [])
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(sites, forKey: .sites)
    }

    public var isEmpty: Bool { sites.isEmpty }

    /// The site to store for a typed value like "https://www.GitHub.com/login" or "github.com".
    /// Nil if it isn't a site, or is a single label like "com" that would cover far too much.
    public static func normalize(_ text: String) -> String? {
        guard let site = AdBlockSites.normalize(text), site.contains(".") else { return nil }
        return site
    }

    /// Whether a cookie's domain (".github.com", "api.github.com") belongs to `site` or one of its subdomains.
    /// A cookie for a parent domain (".google.com" for site "mail.google.com") does not.
    public static func cookieDomain(_ domain: String, isCoveredBy site: String) -> Bool {
        guard let host = cookieHost(domain) else { return false }
        return host == site || host.hasSuffix("." + site)
    }

    /// The entry that covers a cookie's domain: the most specific shared site. Nil when none does.
    public func entry(forCookieDomain domain: String) -> SharedSignIn? {
        guard var candidate = Self.cookieHost(domain) else { return nil }
        while true {
            if let entry = sites.first(where: { $0.site == candidate }) { return entry }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = String(candidate[candidate.index(after: dot)...])
        }
    }

    /// The profile a cookie with this domain is copied from; nil when its site isn't shared.
    public func sourceProfile(forCookieDomain domain: String) -> Profile.ID? {
        entry(forCookieDomain: domain)?.profileID
    }

    public func entry(forSite site: String) -> SharedSignIn? {
        guard let site = Self.normalize(site) else { return nil }
        return sites.first { $0.site == site }
    }

    /// The profiles cookies are copied from, without `excluded` (the agents' own profile).
    public func sourceProfiles(excluding excluded: Profile.ID?) -> Set<Profile.ID> {
        var profiles = Set(sites.map(\.profileID))
        if let excluded { profiles.remove(excluded) }
        return profiles
    }

    /// Shares a site's sign-in from a profile, or moves it to another profile. Returns the stored site, nil if `site` isn't one.
    @discardableResult
    public mutating func share(_ site: String, from profileID: Profile.ID) -> String? {
        guard let site = Self.normalize(site) else { return nil }
        sites.removeAll { $0.site == site }
        sites.append(SharedSignIn(site: site, profileID: profileID))
        sites.sort { $0.site < $1.site }
        return site
    }

    /// Stops sharing a site. Returns its entry, nil if it wasn't shared.
    @discardableResult
    public mutating func unshare(_ site: String) -> SharedSignIn? {
        guard let site = Self.normalize(site), let index = sites.firstIndex(where: { $0.site == site }) else { return nil }
        return sites.remove(at: index)
    }

    /// Drops the sites shared from a deleted profile.
    public mutating func removeSites(from profileID: Profile.ID) {
        sites.removeAll { $0.profileID == profileID }
    }

    /// A cookie domain as a plain lowercase host: no leading or trailing dots.
    static func cookieHost(_ domain: String) -> String? {
        var host = domain.trimmingCharacters(in: .whitespaces).lowercased()
        while host.hasPrefix(".") { host.removeFirst() }
        while host.hasSuffix(".") { host.removeLast() }
        return host.isEmpty ? nil : host
    }
}
