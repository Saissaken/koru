import Foundation

// Cookie banner rejection without WebKit: the settings the bundled script reads, and what it
// reports back. The CookieBanners feature runs DuckDuckGo Autoconsent in its own script world;
// sites the user wants left alone use the same list type as the ad blocker.

/// The settings script that runs right before Autoconsent, in the same script world.
public enum CookieBannerScript {
    /// `var koruCookieBanners = {"skippedSites":[...]};`. The script does nothing on those sites and their subdomains.
    public static func settings(skipping sites: AdBlockSites) -> String {
        sites.scriptVariable("koruCookieBanners", key: "skippedSites")
    }
}

/// A message from the script: a banner was found, rejected, hidden or couldn't be handled.
public struct CookieBannerReport: Codable, Hashable, Sendable {
    /// popupFound, optOutResult, autoconsentDone or autoconsentError.
    public var type: String
    /// The site of the tab, also for banners inside frames.
    public var site: String
    /// The consent tool, like "Cybotcookiebot" or "onetrust".
    public var cmp: String?
    public var result: Bool?
    /// The banner was hidden with CSS, without clicking.
    public var isCosmetic: Bool?
    public var mainFrame: Bool?

    public init(type: String, site: String, cmp: String? = nil, result: Bool? = nil, isCosmetic: Bool? = nil, mainFrame: Bool? = nil) {
        self.type = type
        self.site = site
        self.cmp = cmp
        self.result = result
        self.isCosmetic = isCosmetic
        self.mainFrame = mainFrame
    }
}

/// What happened to cookie banners since launch, newest first. Kept in memory only.
public struct CookieBannerActivity: Sendable {
    public enum Outcome: String, Codable, Sendable {
        /// Found; rejecting.
        case found
        /// Rejected: the "reject all" path was clicked.
        case rejected
        /// Hidden without clicking, because the banner has no reject button.
        case hidden
        /// Couldn't be rejected; the banner stays.
        case failed
    }

    public struct Entry: Codable, Hashable, Sendable {
        public var site: String
        public var cmp: String
        public var outcome: Outcome
        public var date: Date
    }

    public static let limit = 50

    public private(set) var entries: [Entry] = []
    /// Banners rejected or hidden since launch.
    public private(set) var handledCount = 0

    public init() {}

    public mutating func record(_ report: CookieBannerReport, at date: Date = Date()) {
        guard let site = AdBlockSites.normalize(report.site) ?? Self.plain(report.site) else { return }
        let cmp = report.cmp ?? ""
        let outcome: Outcome
        switch report.type {
        case "popupFound": outcome = .found
        case "optOutResult": outcome = report.result == true ? .rejected : .failed
        case "autoconsentDone":
            guard report.isCosmetic == true else { return }
            outcome = .hidden
        case "autoconsentError": outcome = .failed
        default: return
        }
        var alreadyCounted = false
        if let index = entries.firstIndex(where: { $0.site == site && ($0.cmp == cmp || cmp.isEmpty) }) {
            let previous = entries[index]
            if previous.outcome == .rejected {
                switch outcome {
                case .failed: return // an error after a rejection doesn't undo it
                case .hidden: alreadyCounted = true // the rejection was done by hiding it
                case .found, .rejected: break // the banner came back, on another page
                }
            }
            entries.remove(at: index)
        }
        if (outcome == .rejected || outcome == .hidden) && !alreadyCounted { handledCount += 1 }
        entries.insert(Entry(site: site, cmp: cmp.isEmpty ? "unknown" : cmp, outcome: outcome, date: date), at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
    }

    /// The latest entry for a site or one of its subdomains.
    public func latest(for site: String) -> Entry? {
        entries.first { $0.site == site || $0.site.hasSuffix("." + site) }
    }

    /// Hosts the site list doesn't take, like an IP address, kept as typed.
    private static func plain(_ text: String) -> String? {
        let host = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !host.isEmpty, host.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == ":" }) else { return nil }
        return host
    }
}

/// Banners rejected or hidden on one page, for the number by its address. A new page starts at zero.
public struct CookieBannerPageCount: Sendable, Equatable {
    /// The consent tools handled on this page; a tool that reports twice counts once.
    private var handled: Set<String> = []

    public init() {}

    public var count: Int { handled.count }

    /// Counts the report when it says a banner was rejected or hidden. Returns whether the count changed.
    public mutating func record(_ report: CookieBannerReport) -> Bool {
        let isHandled = switch report.type {
        case "optOutResult": report.result == true
        case "autoconsentDone": report.isCosmetic == true
        default: false
        }
        guard isHandled else { return false }
        return handled.insert(report.cmp ?? "unknown").inserted
    }
}
