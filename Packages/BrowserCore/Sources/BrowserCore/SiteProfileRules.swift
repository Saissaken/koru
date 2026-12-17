import Foundation

/// A site that always opens in one profile, like a work tool in the Work profile.
public struct SiteProfileRule: Codable, Hashable, Sendable, Identifiable {
    /// Lowercase host without "www.". Also covers its subdomains.
    public var site: String
    public var profileID: Profile.ID

    public var id: String { site }

    public init(site: String, profileID: Profile.ID) {
        self.site = site
        self.profileID = profileID
    }
}

/// Every site → profile rule, and every app → profile rule (`AppProfileRules.swift`).
/// Stored as SiteProfileRules.json next to Profiles.json.
public struct SiteProfileRules: Codable, Hashable, Sendable {
    /// Sorted by site, one rule per site.
    public private(set) var rules: [SiteProfileRule]
    /// Sorted by app name, one rule per app.
    public internal(set) var apps: [AppProfileRule] = []

    public init(rules: [SiteProfileRule] = [], apps: [AppProfileRule] = []) {
        var bySite: [String: SiteProfileRule] = [:]
        for rule in rules {
            guard let site = Self.normalize(rule.site) else { continue }
            bySite[site] = SiteProfileRule(site: site, profileID: rule.profileID)
        }
        self.rules = bySite.values.sorted { $0.site < $1.site }
        for app in apps { setApp(app.bundleID, name: app.name, to: app.profileID) }
    }

    private enum CodingKeys: String, CodingKey { case rules, apps }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(rules: (try? c.decodeIfPresent([SiteProfileRule].self, forKey: .rules)) ?? [],
                  apps: (try? c.decodeIfPresent([AppProfileRule].self, forKey: .apps)) ?? [])
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(rules, forKey: .rules)
        if !apps.isEmpty { try c.encode(apps, forKey: .apps) }
    }

    /// The site to store for a typed value like "https://www.Example.com/path" or "example.com"; nil if it isn't one.
    public static func normalize(_ text: String) -> String? { AdBlockSites.normalize(text) }

    /// The site of a page address; nil for non-http(s) addresses.
    public static func site(for url: URL) -> String? { AdBlockSites.site(for: url) }

    /// The rule for an address: the most specific site that matches its host or a parent domain.
    public func rule(for url: URL) -> SiteProfileRule? {
        guard var candidate = Self.site(for: url) else { return nil }
        while true {
            if let rule = rule(forSite: candidate) { return rule }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = String(candidate[candidate.index(after: dot)...])
        }
    }

    public func rule(forSite site: String) -> SiteProfileRule? {
        guard let site = Self.normalize(site) else { return nil }
        return rules.first { $0.site == site }
    }

    /// The profile an address should open in, when it isn't `current`. nil means: open it where you are.
    /// A site rule wins over the rule of the app the link came from (`app`, a bundle id): it is
    /// the more specific of the two. Rules pointing at a profile that no longer exists are ignored.
    public func profile(for url: URL, fromApp app: String? = nil, current: Profile.ID, existing: Set<Profile.ID>) -> Profile.ID? {
        let site = rule(for: url).map(\.profileID).flatMap { existing.contains($0) ? $0 : nil }
        let fromApp = app.flatMap { appRule(for: $0) }.map(\.profileID).flatMap { existing.contains($0) ? $0 : nil }
        guard let target = site ?? fromApp, target != current else { return nil }
        return target
    }

    /// Adds or replaces the rule for a site. Returns the stored site, nil if `site` isn't a site.
    @discardableResult
    public mutating func set(_ site: String, to profileID: Profile.ID) -> String? {
        guard let site = Self.normalize(site) else { return nil }
        rules.removeAll { $0.site == site }
        rules.append(SiteProfileRule(site: site, profileID: profileID))
        rules.sort { $0.site < $1.site }
        return site
    }

    /// Removes the rule for a site. Returns it, nil if there was none.
    @discardableResult
    public mutating func remove(_ site: String) -> SiteProfileRule? {
        guard let site = Self.normalize(site), let index = rules.firstIndex(where: { $0.site == site }) else { return nil }
        return rules.remove(at: index)
    }

    /// Drops the rules of a deleted profile.
    public mutating func removeRules(for profileID: Profile.ID) {
        rules.removeAll { $0.profileID == profileID }
        apps.removeAll { $0.profileID == profileID }
    }
}
