import Foundation

public enum SidebarPosition: String, Codable, Sendable, CaseIterable {
    case leading, trailing
}

public enum UpdateChannel: String, Codable, Sendable, CaseIterable {
    case stable, nightly
}

/// Everything the user can change in Settings. Missing keys decode to defaults,
/// so adding a setting never breaks an existing Settings.json.
public struct BrowserSettings: Codable, Sendable, Equatable {
    public var sidebarPosition: SidebarPosition = .leading
    public var isSidebarVisible: Bool = true
    /// The sidebar's width in points; drag its edge to change it. Always within `sidebarWidths`.
    public var sidebarWidth: Double = BrowserSettings.defaultSidebarWidth {
        didSet { sidebarWidth = Self.clampedSidebarWidth(sidebarWidth) }
    }
    /// The sidebar folded to a column of icons (`SidebarEdgeDrag`); `sidebarWidth` is kept for unfolding.
    public var sidebarShowsIcons: Bool = false
    public var searchEngine: SearchEngine = .google
    /// Keywords that search one site from ⌘T, like "yt cats".
    public var searchShortcuts = SearchShortcutSettings()
    public var updateChannel: UpdateChannel = .stable
    /// Minutes before an unused tab goes to sleep. 0 means never.
    public var hibernateAfterMinutes: Int = 15
    /// How long a tab goes unused before it closes into the Archive, like Arc.
    public var archiveAfter: ArchiveAfter = .twelveHours
    /// Feature on/off choices by feature id. Missing means the feature's default.
    public var features: [String: Bool] = [:]
    /// Which browser Koru tells sites it is, overall and per site.
    public var userAgents = UserAgentRules()
    /// ⌘Q asks before quitting, so a slip doesn't close every tab.
    public var confirmsQuit: Bool = true
    /// Two-finger swipe on the trackpad goes back and forward.
    public var swipesBetweenPages: Bool = true
    /// ⌘T also finds pages by what they're about, from an index kept on this Mac.
    public var searchesByMeaning: Bool = true
    /// ⌘T offers to do what a sentence asks, with Apple's on-device model, where the Mac has it.
    public var naturalLanguageCommands: Bool = true
    /// Where downloads go. Nil means the Downloads folder.
    public var downloadLocation: DownloadLocation?
    /// Each download asks where to save its file, starting in the download folder.
    public var asksWhereToSave: Bool = false
    /// `http://` addresses are tried over HTTPS first. See `HTTPSUpgrade`.
    public var upgradesToHTTPS: Bool = true
    /// WebKit's fingerprinting protection on every page. Off by default: it can break some sites.
    /// See `FingerprintingProtection`.
    public var protectsFromFingerprinting: Bool = false
    /// Handoff: the current tab shows up on the user's iPhone and iPad. Never for private windows.
    public var handsOffPages: Bool = true
    /// Pages served from this Mac (localhost) get developer mode's border and tools (`DeveloperMode`).
    public var developerMode: Bool = true
    /// The sidebar takes the color of the page in front (its `theme-color`) instead of the
    /// profile's. Off by default: some pages pick colors that don't suit a sidebar. See `PageColor`.
    public var sidebarUsesPageColor: Bool = false
    /// Profiles that lock with Touch ID when you come back after `lockAfterMinutes` away, and at
    /// launch. Empty by default. See `ProfileLock`.
    public var lockedProfiles: [Profile.ID] = []
    /// Private windows lock the same way. Off by default.
    public var locksPrivateWindows: Bool = false
    /// How long Koru, or the Mac, is away before a lockable profile locks. One of `ProfileLock.afterChoices`.
    public var lockAfterMinutes: Int = 5
    /// The welcome tour has been seen or skipped. A clean install starts without it.
    public var hasCompletedOnboarding: Bool = false
    /// Every profile's cookies and website data go when Koru quits, except `sitesKeptOnQuit`.
    /// Off by default. See `SiteDataOnQuit`.
    public var clearsSiteDataOnQuit: Bool = false
    /// Sites like "github.com" whose data stays when Koru quits, sorted.
    public var sitesKeptOnQuit: [String] = []

    public static let defaultSidebarWidth = 240.0
    public static let sidebarWidths = 200.0...420.0

    /// A width the sidebar can take: inside `sidebarWidths`, in whole points.
    public static func clampedSidebarWidth(_ width: Double) -> Double {
        guard width.isFinite else { return defaultSidebarWidth }
        return min(max(width, sidebarWidths.lowerBound), sidebarWidths.upperBound).rounded()
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BrowserSettings()
        sidebarPosition = (try? c.decodeIfPresent(SidebarPosition.self, forKey: .sidebarPosition)) ?? d.sidebarPosition
        isSidebarVisible = (try? c.decodeIfPresent(Bool.self, forKey: .isSidebarVisible)) ?? d.isSidebarVisible
        sidebarWidth = Self.clampedSidebarWidth((try? c.decodeIfPresent(Double.self, forKey: .sidebarWidth)) ?? d.sidebarWidth)
        sidebarShowsIcons = (try? c.decodeIfPresent(Bool.self, forKey: .sidebarShowsIcons)) ?? d.sidebarShowsIcons
        searchEngine = (try? c.decodeIfPresent(SearchEngine.self, forKey: .searchEngine)) ?? d.searchEngine
        searchShortcuts = (try? c.decodeIfPresent(SearchShortcutSettings.self, forKey: .searchShortcuts)) ?? d.searchShortcuts
        updateChannel = (try? c.decodeIfPresent(UpdateChannel.self, forKey: .updateChannel)) ?? d.updateChannel
        hibernateAfterMinutes = (try? c.decodeIfPresent(Int.self, forKey: .hibernateAfterMinutes)) ?? d.hibernateAfterMinutes
        archiveAfter = (try? c.decodeIfPresent(ArchiveAfter.self, forKey: .archiveAfter)) ?? d.archiveAfter
        features = (try? c.decodeIfPresent([String: Bool].self, forKey: .features)) ?? d.features
        userAgents = (try? c.decodeIfPresent(UserAgentRules.self, forKey: .userAgents)) ?? d.userAgents
        confirmsQuit = (try? c.decodeIfPresent(Bool.self, forKey: .confirmsQuit)) ?? d.confirmsQuit
        swipesBetweenPages = (try? c.decodeIfPresent(Bool.self, forKey: .swipesBetweenPages)) ?? d.swipesBetweenPages
        searchesByMeaning = (try? c.decodeIfPresent(Bool.self, forKey: .searchesByMeaning)) ?? d.searchesByMeaning
        naturalLanguageCommands = (try? c.decodeIfPresent(Bool.self, forKey: .naturalLanguageCommands)) ?? d.naturalLanguageCommands
        downloadLocation = (try? c.decodeIfPresent(DownloadLocation.self, forKey: .downloadLocation)) ?? d.downloadLocation
        asksWhereToSave = (try? c.decodeIfPresent(Bool.self, forKey: .asksWhereToSave)) ?? d.asksWhereToSave
        upgradesToHTTPS = (try? c.decodeIfPresent(Bool.self, forKey: .upgradesToHTTPS)) ?? d.upgradesToHTTPS
        protectsFromFingerprinting = (try? c.decodeIfPresent(Bool.self, forKey: .protectsFromFingerprinting)) ?? d.protectsFromFingerprinting
        handsOffPages = (try? c.decodeIfPresent(Bool.self, forKey: .handsOffPages)) ?? d.handsOffPages
        developerMode = (try? c.decodeIfPresent(Bool.self, forKey: .developerMode)) ?? d.developerMode
        sidebarUsesPageColor = (try? c.decodeIfPresent(Bool.self, forKey: .sidebarUsesPageColor)) ?? d.sidebarUsesPageColor
        lockedProfiles = (try? c.decodeIfPresent([Profile.ID].self, forKey: .lockedProfiles)) ?? d.lockedProfiles
        locksPrivateWindows = (try? c.decodeIfPresent(Bool.self, forKey: .locksPrivateWindows)) ?? d.locksPrivateWindows
        lockAfterMinutes = ProfileLock.validAfter((try? c.decodeIfPresent(Int.self, forKey: .lockAfterMinutes)) ?? d.lockAfterMinutes)
        clearsSiteDataOnQuit = (try? c.decodeIfPresent(Bool.self, forKey: .clearsSiteDataOnQuit)) ?? d.clearsSiteDataOnQuit
        sitesKeptOnQuit = (try? c.decodeIfPresent([String].self, forKey: .sitesKeptOnQuit)) ?? d.sitesKeptOnQuit
        // Settings saved before the tour existed belong to someone who already uses Koru: no tour.
        hasCompletedOnboarding = (try? c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding)) ?? true
    }
}
