import Foundation

/// What the user chose for one site with ⇧⌘D: always dark, or never darkened.
public enum DarkPagesSiteMode: String, Codable, Hashable, Sendable {
    case dark
    case light
}

/// The dark pages choices: whether light pages are darkened by themselves, and the sites the user
/// set by hand. Stored by the feature as Settings.json.
public struct DarkPagesSettings: Codable, Hashable, Sendable {
    /// While the Mac is in Dark Mode, darken pages whose background is light.
    public var autoDarken: Bool
    /// Lowercase hosts without "www.". A site also covers its subdomains; the most specific wins.
    public private(set) var sites: [String: DarkPagesSiteMode]

    public init(autoDarken: Bool = true, sites: [String: DarkPagesSiteMode] = [:]) {
        self.autoDarken = autoDarken
        var clean: [String: DarkPagesSiteMode] = [:]
        for (site, mode) in sites {
            if let site = Self.normalize(site) { clean[site] = mode }
        }
        self.sites = clean
    }

    private enum CodingKeys: String, CodingKey { case autoDarken, sites }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(autoDarken: (try? c.decodeIfPresent(Bool.self, forKey: .autoDarken)) ?? true,
                  sites: (try? c.decodeIfPresent([String: DarkPagesSiteMode].self, forKey: .sites)) ?? [:])
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(autoDarken, forKey: .autoDarken)
        try c.encode(sites, forKey: .sites)
    }

    /// The site to store for a typed value like "https://www.Example.com/path"; nil if it isn't one.
    public static func normalize(_ text: String) -> String? { AdBlockSites.normalize(text) }

    /// The site of a page address; nil for non-http(s) addresses.
    public static func site(for url: URL) -> String? { AdBlockSites.site(for: url) }

    /// The choice that applies to a host: its own, or the closest parent domain's.
    public func mode(forHost host: String) -> DarkPagesSiteMode? {
        guard var candidate = AdBlockSites.site(host: host) else { return nil }
        while true {
            if let mode = sites[candidate] { return mode }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = String(candidate[candidate.index(after: dot)...])
        }
    }

    /// Sets or clears (nil) the choice for a site. Returns the stored site, or nil if it isn't one.
    @discardableResult
    public mutating func setMode(_ mode: DarkPagesSiteMode?, for site: String) -> String? {
        guard let site = Self.normalize(site) else { return nil }
        sites[site] = mode
        return site
    }

    /// Whether any page could be drawn dark, so Dark Reader has to be in pages at all: while the Mac
    /// is dark with the automatic setting on, or when a site is set to always dark.
    public func needsScript(macIsDark: Bool) -> Bool {
        (autoDarken && macIsDark) || sites.values.contains(.dark)
    }

    /// Whether a page is drawn dark. `pageIsLight` is what the page's own colors say, nil when not known yet.
    public func isDark(host: String, macIsDark: Bool, pageIsLight: Bool?) -> Bool {
        switch mode(forHost: host) {
        case .dark: true
        case .light: false
        case nil: autoDarken && macIsDark && pageIsLight == true
        }
    }
}

/// Which sites were found light or dark, so a light site is darkened before it paints the next time
/// instead of flashing white. Stored by the feature as Detected.json.
public struct DarkPagesDetections: Codable, Hashable, Sendable {
    public struct Entry: Codable, Hashable, Sendable {
        public var isLight: Bool
        public var checkedAt: Date
    }

    /// Older results are checked again on the next visit.
    public static let freshFor: TimeInterval = 7 * 24 * 60 * 60
    public static let limit = 1000

    public private(set) var entries: [String: Entry]

    public init(entries: [String: Entry] = [:]) {
        self.entries = entries
    }

    /// Records what a page's colors said. Keeps the most recent `limit` sites.
    public mutating func record(host: String, isLight: Bool, at date: Date = Date()) {
        guard let site = AdBlockSites.site(host: host) else { return }
        entries[site] = Entry(isLight: isLight, checkedAt: date)
        if entries.count > Self.limit {
            let oldest = entries.sorted { $0.value.checkedAt < $1.value.checkedAt }.prefix(entries.count - Self.limit)
            for (site, _) in oldest { entries[site] = nil }
        }
    }

    /// Sites found light recently enough to darken right away.
    public func freshLightSites(now: Date = Date()) -> [String] {
        entries.filter { $0.value.isLight && now.timeIntervalSince($0.value.checkedAt) < Self.freshFor }.map(\.key).sorted()
    }

    public func isLight(host: String) -> Bool? {
        AdBlockSites.site(host: host).flatMap { entries[$0]?.isLight }
    }
}

/// What the page script needs to decide, as JSON. Its keys are read by darkpages.js.
public struct DarkPagesPageConfig: Codable, Hashable, Sendable {
    public var auto: Bool
    public var sites: [String: DarkPagesSiteMode]
    /// Sites known to be light, darkened at document start.
    public var light: [String]

    public init(settings: DarkPagesSettings, detections: DarkPagesDetections, now: Date = Date()) {
        auto = settings.autoDarken
        sites = settings.sites
        light = detections.freshLightSites(now: now)
    }

    public var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}
