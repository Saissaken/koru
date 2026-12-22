import BrowserCore
import FeatureKit
import Foundation
import Observation
import WebEngine
import WebKit

/// State of the browser for the UI: profiles, settings and the active profile's tabs.
@MainActor
@Observable
public final class BrowserModel {
    public private(set) var profiles: ProfileList {
        didSet { if profiles != oldValue { profilesStore.save(profiles, with: .shared) } }
    }
    public var settings: BrowserSettings {
        didSet {
            guard settings != oldValue else { return }
            settingsStore.save(settings, with: .shared)
            if settings.features != oldValue.features { applyFeatures() }
            if settings.searchesByMeaning != oldValue.searchesByMeaning { searchByMeaningChanged() }
            WebEngine.userAgentRules = settings.userAgents
            if settings.downloadLocation != oldValue.downloadLocation { applyDownloadLocation() }
            downloadManager.asksWhereToSave = settings.asksWhereToSave
            WebEngine.upgradesToHTTPS = settings.upgradesToHTTPS
            WebEngine.protectsFromFingerprinting = settings.protectsFromFingerprinting
        }
    }
    /// Every optional feature the app was built with, on or off.
    @ObservationIgnored public let features: [any BrowserFeature]
    /// The window's undo stack, for ⌘Z after closing a tab. Set by the window.
    @ObservationIgnored public weak var undoManager: UndoManager?
    @ObservationIgnored private var commandBarDraft = CommandBarDraft()
    @ObservationIgnored private var commandBarText = ""
    /// The command bar, when it's open.
    public internal(set) var commandBar: CommandBarState?
    /// Natural-language commands in the command bar: thinking, a preview, or why it couldn't.
    public let assistant = CommandAssistant()
    /// The command bar's folded text, built on the first typed key after it opens and reused while it stays open.
    @ObservationIgnored private var commandBarIndex: CommandBarIndex?
    @ObservationIgnored private var commandBarIndexProfile: Profile.ID?
    /// `activeSearchShortcuts` and what it was merged from: asked for on every keystroke in ⌘T.
    @ObservationIgnored var mergedSearchShortcuts: (settings: SearchShortcutSettings, learned: SiteSearches, merged: SearchShortcutSettings)?
    /// Every command the app can run. The command bar, the menus and agents all go through it.
    @ObservationIgnored public private(set) var commands = CommandCatalog()
    @ObservationIgnored var commandHandlers: [CommandID: CommandHandler] = [:]
    /// The last command that started, for freeze reports (see `MainThreadWatchdog`).
    @ObservationIgnored var lastCommand: CommandID?
    /// What agents are doing, for the indicator and the Follow and Stop buttons.
    public internal(set) var agent = AgentActivity()
    /// Apps allowed to control Koru over MCP.
    public internal(set) var agentAccess: AgentAccess {
        didSet { if agentAccess != oldValue { agentAccessStore.save(agentAccess, with: .shared) } }
    }
    @ObservationIgnored private let agentAccessStore: JSONFileStore<AgentAccess>
    /// ChatGPT's access over the internet. Never saved, so quitting turns it off.
    public internal(set) var remoteAccess = RemoteAccess()
    /// The version of a downloaded update waiting for a restart; nil when there is none.
    public internal(set) var updateReady: String?
    @ObservationIgnored var restartToUpdate: (@MainActor () -> Void)?
    /// "What's new" lines on screen, after an update or from ⌘T. Empty when hidden.
    public internal(set) var whatsNew: [ReleaseNotes.Item] = []
    /// The site information popover by the lock, open from a click or ⌘T "Site Information".
    public var isSiteInfoShown = false
    /// Tabs in responsive design mode (`dev.responsive`) and their size, until Koru quits.
    public internal(set) var responsiveViewports: [Tab.ID: ResponsiveViewport] = [:]
    /// Develop › Disable Caches is on, for its checkmark.
    public internal(set) var areCachesDisabled = false
    /// The release page for this build, linked from "What's new".
    @ObservationIgnored public internal(set) var releaseURL: URL?
    @ObservationIgnored var currentNotes: [ReleaseNotes.Item] = []
    @ObservationIgnored let seenNotesStore: JSONFileStore<[String]>
    /// Every build's notes, for the Release Notes view.
    @ObservationIgnored public internal(set) var releaseNotes = ReleaseNotes(markdown: "")
    /// The version this build is, for the headings of What's New.
    @ObservationIgnored public internal(set) var version = ""
    /// The Release Notes view over the window, from What's New or ⌘T "Release Notes".
    public var isReleaseNotesShown = false
    /// Goes up by one for each confetti burst; the window throws one when it changes.
    public internal(set) var celebrations = 0
    @ObservationIgnored let lastLaunchStore: JSONFileStore<[String: String]>
    /// Sites that always open in a given profile.
    public internal(set) var siteRules: SiteProfileRules {
        didSet { if siteRules != oldValue { siteRulesStore.save(siteRules, with: .shared) } }
    }
    @ObservationIgnored private let siteRulesStore: JSONFileStore<SiteProfileRules>
    /// The welcome tour's page while it is open. Nil when it isn't.
    public internal(set) var onboarding: OnboardingStep?
    /// A short confirmation over the page, like "Link Copied". Nil when none is showing.
    public internal(set) var toast: Toast?
    @ObservationIgnored var toastTask: Task<Void, Never>?
    /// A feature's card over the page, like an on-device AI answer. Nil when none is showing.
    public internal(set) var featureCard: FeatureCard?
    /// The tab whose name is being edited in the sidebar (Rename Tab). Nil when none is.
    public internal(set) var renamingTabID: Tab.ID?
    /// The sidebar folder whose name is being edited (`folders.rename` without a new name).
    public internal(set) var renamingFolder: String?
    /// What the toast's Undo button puts back. Nil when the toast has no Undo.
    @ObservationIgnored var toastUndo: UndoOnce?
    /// ⌃Tab while ⌃ is held: the recent tabs and the one picked. Nil when no switch is going on.
    public internal(set) var recentSwitch: RecentTabSwitch?
    /// The recent-tabs list is on screen; it shows only if ⌃ stays down a moment, so a quick tap doesn't flash it.
    public internal(set) var isRecentSwitchShown = false
    /// The window holds ⌃ after a recent-tab key, so presses walk the list until it's let go.
    @ObservationIgnored var holdsRecentSwitch = false
    @ObservationIgnored var recentSwitchTask: Task<Void, Never>?
    /// Keyboard shortcuts: Koru's defaults with the user's changes.
    public internal(set) var shortcuts: Shortcuts {
        didSet {
            guard shortcuts != oldValue else { return }
            shortcutsStore.save(shortcuts, with: .shared)
            shortcutsDidChange?(shortcuts)
        }
    }
    @ObservationIgnored private let shortcutsStore: JSONFileStore<Shortcuts>
    /// Called when shortcuts change, so the menus can show the new keys.
    @ObservationIgnored var shortcutsDidChange: (@MainActor (Shortcuts) -> Void)?
    /// Sites whose sign-ins are copied into the agent profile. Empty until the user shares one.
    public internal(set) var sharedSignIns: SharedSignIns {
        didSet { if sharedSignIns != oldValue { sharedSignInsStore.save(sharedSignIns, with: .shared) } }
    }
    @ObservationIgnored private let sharedSignInsStore: JSONFileStore<SharedSignIns>

    /// Browsers offered for import in the sidebar (Arc first) until you import or close the card.
    public internal(set) var importOffer: [ImportSourceInfo] = []
    /// An import is running; the card shows progress.
    public internal(set) var isImporting = false

    /// Crash and hang reports kept on this Mac, newest first, for Settings › Privacy.
    /// `CrashReporter` keeps it current.
    public internal(set) var crashReports: [CrashReport] = []

    /// Every download, newest first, for the panel and `downloads.list`.
    public internal(set) var downloads = DownloadList()
    /// How fast running downloads go, for "2 min left".
    var downloadSpeed = DownloadSpeedometer()
    /// The downloads panel is on screen.
    public internal(set) var isShowingDownloads = false
    @ObservationIgnored let downloadManager: DownloadManager
    @ObservationIgnored let downloadsStore: JSONFileStore<DownloadList>
    @ObservationIgnored var savedDownloadsKey: [String] = []
    /// The screenshot picker over the page, while it's open, in the mode it's in.
    public internal(set) var screenshotPicker: ScreenshotMode?
    /// Profiles and the private window covered until Touch ID unlocks them (`BrowserModel+ProfileLock`).
    public internal(set) var lockedTargets: Set<ProfileLock.Target> = []
    /// When Koru or the Mac went away, to lock what locks by itself on the way back.
    @ObservationIgnored var awaySince: Date?
    @ObservationIgnored var lockObservers: [NSObjectProtocol] = []

    /// Numbers features show by a tab's address, by tab and feature.
    public internal(set) var pageBadges: [Tab.ID: [String: PageBadge]] = [:]
    /// The chosen download folder while Koru holds its security-scoped access.
    @ObservationIgnored var downloadFolderAccess: URL?
    /// Pages checked in the background for a condition (`watch.*`).
    @ObservationIgnored let pageWatcher: PageWatcher
    /// Downloads started in a private window: listed until Koru quits, never written to Downloads.json.
    @ObservationIgnored var privateDownloads: Set<Download.ID> = []
    /// Downloads agents started: the only ones agents may list, cancel or resume.
    @ObservationIgnored var agentDownloads: Set<Download.ID> = []

    @ObservationIgnored private(set) var sessions: [Profile.ID: ProfileSession] = [:]
    /// Every profile opened since launch. See BrowserModel+Media.swift.
    var liveSessions: [ProfileSession] { Array(sessions.values) + [privateSession].compactMap { $0 } }
    /// The tab the media keys and ⌘T "Play or Pause Media" control.
    @ObservationIgnored var mediaFocus = MediaFocus()
    /// The private session the window shows instead of the active profile, while browsing privately.
    /// Never in `sessions`, so agents, saving and Profiles.json never reach it. See BrowserModel+Private.swift.
    var privateSession: ProfileSession?
    @ObservationIgnored let directory: URL
    @ObservationIgnored private let profilesStore: JSONFileStore<ProfileList>
    @ObservationIgnored private let settingsStore: JSONFileStore<BrowserSettings>
    @ObservationIgnored private var hibernationTask: Task<Void, Never>?
    /// Background tabs burning CPU, read every 15 seconds. See BrowserModel+CPUWatch.swift.
    @ObservationIgnored var cpuWatch = CPUWatch()
    @ObservationIgnored private var cpuWatchTask: Task<Void, Never>?
    /// Profiles whose pages changed since features were last told.
    @ObservationIgnored private var pendingPageChanges: Set<Profile.ID> = []
    /// Wakes hibernation when macOS reports memory pressure (warning, critical).
    @ObservationIgnored private var memoryPressureSources: [any DispatchSourceMemoryPressure] = []

    /// - Parameter downloadsFolder: where downloads go. Default: the user's Downloads folder.
    public init(storageDirectory: URL, features: [any BrowserFeature] = [], downloadsFolder: URL? = nil) {
        self.features = features
        directory = storageDirectory
        profilesStore = JSONFileStore(url: storageDirectory.appendingPathComponent("Profiles.json"))
        settingsStore = JSONFileStore(url: storageDirectory.appendingPathComponent("Settings.json"))
        let loadedSettings = settingsStore.load() ?? BrowserSettings()
        settings = loadedSettings
        WebEngine.userAgentRules = loadedSettings.userAgents
        WebEngine.upgradesToHTTPS = loadedSettings.upgradesToHTTPS
        WebEngine.protectsFromFingerprinting = loadedSettings.protectsFromFingerprinting

        agentAccessStore = JSONFileStore(url: storageDirectory.appendingPathComponent("Agents.json"))
        agentAccess = agentAccessStore.load() ?? AgentAccess()
        seenNotesStore = JSONFileStore(url: storageDirectory.appendingPathComponent("SeenReleaseNotes.json"))
        lastLaunchStore = JSONFileStore(url: storageDirectory.appendingPathComponent("LastLaunchedVersion.json"))
        downloadsStore = JSONFileStore(url: storageDirectory.appendingPathComponent("Downloads.json"))
        let pastDownloads = (downloadsStore.load() ?? DownloadList()).afterRelaunch()
        downloads = pastDownloads
        downloadManager = DownloadManager(list: pastDownloads, folder: downloadsFolder)
        siteRulesStore = JSONFileStore(url: storageDirectory.appendingPathComponent("SiteProfileRules.json"))
        siteRules = siteRulesStore.load() ?? SiteProfileRules()
        shortcutsStore = JSONFileStore(url: storageDirectory.appendingPathComponent("Shortcuts.json"))
        shortcuts = shortcutsStore.load() ?? Shortcuts()
        sharedSignInsStore = JSONFileStore(url: storageDirectory.appendingPathComponent("SharedSignIns.json"))
        sharedSignIns = sharedSignInsStore.load() ?? SharedSignIns()
        pageWatcher = PageWatcher(directory: storageDirectory)
        let loaded = profilesStore.load()
        // Missing or unreadable (set aside by the store): rebuild from the profile folders on disk,
        // so a damaged Profiles.json never orphans every profile's tabs and sign-ins.
        profiles = loaded ?? ProfileList.recovered(folderNames: Self.profileFolderNames(in: storageDirectory))
        if loaded == nil {
            profilesStore.save(profiles, with: .shared)
            Self.migrateSingleSession(in: storageDirectory, to: profileDirectory(profiles.activeID))
        }
        startHibernation()
        cpuWatchTask = startCPUWatch()
        downloadManager.onChange = { [weak self] list in self?.downloadsDidChange(list) }
        downloadManager.chooseDestination = { [weak self] suggested in await self?.askWhereToSave(suggested) }
        downloadManager.asksWhereToSave = settings.asksWhereToSave
        applyDownloadLocation()
        downloadManager.recordsWhereFrom = { [weak self] id in self?.privateDownloads.contains(id) == false }
        for feature in features { feature.attach(to: self) }
        WebNotificationCenter.shared.onClick = { [weak self] profile, tab, id in
            self?.openNotification(profile: profile, tab: tab, id: id)
        }
        connectPageWatcher()
        startLiveFolders()
    }

    // MARK: Features

    public func isEnabled(_ feature: any BrowserFeature) -> Bool {
        settings.features[feature.id] ?? feature.isEnabledByDefault
    }

    public func setEnabled(_ feature: any BrowserFeature, _ on: Bool) {
        settings.features[feature.id] = on
    }

    var enabledFeatures: [any BrowserFeature] { features.filter { isEnabled($0) } }

    /// Reinstalls the features that are on into every open profile.
    func applyFeatures() {
        let enabled = enabledFeatures
        let on = Set(enabled.map { $0.id })
        let kept = pageBadges.compactMapValues { badges in
            let left = badges.filter { on.contains($0.key) }
            return left.isEmpty ? nil : left
        }
        if kept != pageBadges { pageBadges = kept }
        for session in Array(sessions.values) + (privateSession.map { [$0] } ?? []) {
            session.install(enabled)
        }
    }

    /// Scripts installed in the active profile. For tests and diagnostics.
    public var installedScriptCount: Int { session.installedScriptCount }

    /// Checks about once a minute for tabs idle long enough to sleep, and right away when macOS
    /// says memory is low. The tolerance lets macOS group the wakeup with others to save battery.
    private func startHibernation() {
        hibernationTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60), tolerance: .seconds(15))
                self?.archiveIdleTabs()
                await self?.hibernateIdleTabs()
            }
        }
        let events: [(DispatchSource.MemoryPressureEvent, Hibernation.Pressure)] = [(.warning, .warning), (.critical, .critical)]
        for (event, pressure) in events {
            let source = DispatchSource.makeMemoryPressureSource(eventMask: event, queue: .main)
            source.setEventHandler { [weak self] in
                guard let self else { return }
                Task { @MainActor in await self.hibernateIdleTabs(pressure: pressure) }
            }
            source.activate()
            memoryPressureSources.append(source)
        }
    }

    public func hibernateIdleTabs(pressure: Hibernation.Pressure = .normal, now: Date = Date()) async {
        let minutes = settings.hibernateAfterMinutes
        let active = profiles.activeID
        let agents = profiles.agentWorkspaceID
        let agentsWork = agent.isWorking(now: now)
        for (id, session) in sessions {
            if !agentsWork { session.throttleHiddenPages() }
            let agentTabs = id == agents ? agent.focusedTabs : []
            await session.hibernateIdleTabs(after: minutes, keepSelected: id == active, protecting: agentTabs, pressure: pressure, now: now)
        }
    }

    /// Live web views across every profile. Used by tests and diagnostics.
    public var awakePageCount: Int { sessions.values.reduce(0) { $0 + $1.awakeCount } }

    /// Builds before profiles kept their tabs in one Session.json at the top level.
    private static func migrateSingleSession(in directory: URL, to profileDirectory: URL) {
        let old = directory.appendingPathComponent("Session.json")
        guard FileManager.default.fileExists(atPath: old.path) else { return }
        try? FileManager.default.createDirectory(at: profileDirectory, withIntermediateDirectories: true)
        try? FileManager.default.moveItem(at: old, to: profileDirectory.appendingPathComponent("Session.json"))
    }

    private static func profileFolderNames(in directory: URL) -> [String] {
        let profiles = directory.appendingPathComponent("Profiles", isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(atPath: profiles.path)) ?? []
    }

    private func profileDirectory(_ id: Profile.ID) -> URL {
        directory.appendingPathComponent("Profiles", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
    }

    // MARK: Active profile

    public var activeProfile: Profile { profiles.active }

    /// The session on screen: the private one while browsing privately, else the active profile's.
    var session: ProfileSession { privateSession ?? session(for: profiles.activeID) }

    /// Where agents' commands run: the agent profile from Settings › Agents, or the active one.
    var agentSession: ProfileSession { session(for: profiles.agentWorkspaceID) }

    func session(for id: Profile.ID) -> ProfileSession {
        if let session = sessions[id] { return session }
        let session = ProfileSession(profileID: id, directory: profileDirectory(id))
        sessions[id] = session
        useProxy(of: id, in: session)
        session.selectsOpenedPage = { [weak self, weak session] newTab, opener in
            guard let self, let session else { return true }
            return pageOpened(newTab, from: opener, in: session)
        }
        watchDownloads(of: session)
        connectRouting(session)
        connectErrorPages(session)
        connectPasskeyNotice(session)
        connectFeatures(session)
        session.semantic.isEnabled = { [weak self] in self?.settings.searchesByMeaning ?? false }
        session.semantic.start()
        watchMedia(of: session)
        let enabled = enabledFeatures
        session.install(enabled)
        return session
    }

    public var tabs: TabList { session.tabs }
    /// The tab's live page, without its load progress (`progress(of:)`); nil while the tab sleeps.
    public func state(of id: Tab.ID) -> PageState? { session.pageModels[id]?.state }
    /// How far the tab's page has loaded, from 0 to 1. Only the loading bar reads it, so a tick
    /// redraws nothing else.
    public func progress(of id: Tab.ID) -> Double? { session.pageModels[id]?.progress }
    /// The tab's observed page, for a view that shows one tab: it redraws only when that page changes.
    func pageModel(of id: Tab.ID) -> PageModel? { session.pageModels[id] }
    public var selectedPage: PageController? { session.selectedPage }
    public func page(for id: Tab.ID) -> PageController { session.page(for: id) }

    // MARK: Profiles

    public func switchProfile(to id: Profile.ID) {
        guard !isPrivate else { return }
        commandBar = nil
        profiles.activate(id)
    }

    public func switchProfile(position: Int) {
        guard !isPrivate else { return }
        commandBar = nil
        profiles.activate(position: position)
    }

    /// Switches to the profile `step` places away (1 next, -1 previous): ⌥⌘→, ⌥⌘← and the sidebar
    /// swipe. False at either end and in a private window.
    @discardableResult
    public func switchProfile(step: Int) -> Bool {
        guard !isPrivate, let target = profiles.neighbor(step) else { return false }
        switchProfile(to: target.id)
        return true
    }

    /// What a profile's sidebar lists, for the swipe's preview of the profile coming in.
    /// Loads that profile's tabs if needed, so switching to it right after is instant too.
    func sidebarContent(of id: Profile.ID) -> (favorites: [Favorite], tabs: [Tab], selected: Tab.ID?) {
        let session = session(for: id)
        return (session.library.favorites, session.listedTabs, session.tabs.selectedID)
    }

    public func addProfile() {
        guard !isPrivate else { return }
        commandBar = nil
        // Each new profile gets a color no other profile has, so the sidebar tells them apart.
        profiles.add(Profile(
            name: profiles.suggestedName(base: String(localized: "Profile")),
            symbol: Profile.symbols[profiles.profiles.count % Profile.symbols.count],
            color: ProfileColor.suggested(avoiding: profiles.profiles.map(\.color))
        ))
        if tabs.isEmpty { openCommandBar(.newTab) }
    }

    /// Reorders profiles; ⌃1…⌃9 follow the new order.
    public func moveProfile(_ id: Profile.ID, to index: Int) { profiles.move(id, to: index) }

    public func updateProfile(_ id: Profile.ID, _ change: (inout Profile) -> Void) {
        profiles.update(id, change)
    }

    /// The profile agents work in, or nil when they use the active one.
    public var agentProfile: Profile? { profiles.agentProfileID.flatMap(profiles.profile) }

    /// Chooses where agents work. `.new` adds an empty profile for them without switching to it.
    @discardableResult
    public func setAgentProfile(_ choice: AgentProfileChoice) -> Profile? {
        switch choice {
        case .active:
            profiles.setAgentProfile(nil)
        case .new:
            let profile = Profile(name: profiles.suggestedAgentProfileName(base: String(localized: "Agents")), symbol: Profile.agentSymbol)
            profiles.add(profile, activate: false)
            profiles.setAgentProfile(profile.id)
        case .profile(let id):
            profiles.setAgentProfile(id)
        }
        // The agent's tab was in the old profile; it starts fresh in the new one.
        agent.keep(only: Set(agentSession.tabs.tabs.map(\.id)))
        return agentProfile
    }

    /// Deletes a profile with its tabs, cookies and website data. The last profile can't be deleted.
    public func deleteProfile(_ id: Profile.ID) async {
        guard profiles.profiles.count > 1 else { return }
        commandBar = nil
        // An open profile's containers may not be on disk yet: its writes are still queued.
        var containers = ProfileSession.containersStore(in: profileDirectory(id)).load()?.containers ?? []
        if let session = sessions.removeValue(forKey: id) {
            containers = session.containers.containers
            session.cancelSave()
            session.discardAllPages()
        }
        profiles.remove(id)
        siteRules.removeRules(for: id)
        sharedSignIns.removeSites(from: id)
        ProxyPasswords.set(nil, for: id)
        try? FileManager.default.removeItem(at: profileDirectory(id))
        try? await WKWebsiteDataStore.remove(forIdentifier: id)
        for container in containers { try? await WKWebsiteDataStore.remove(forIdentifier: container.id) }
    }

    public func exportBackup(of id: Profile.ID) -> ProfileBackup? {
        guard let profile = profiles.profile(id) else { return nil }
        let session = session(for: id)
        session.saveNow()
        return ProfileBackup(profile: profile, tabs: session.tabs, library: session.library)
    }

    /// Adds the backup as a new profile and switches to it.
    @discardableResult
    public func importBackup(_ data: Data) throws -> Profile {
        guard !isPrivate else { throw CommandError.unavailable(PrivateBrowsing.refusal) }
        let backup = try ProfileBackup.decode(data)
        let (profile, tabs, library) = backup.importable(existingNames: Set(profiles.profiles.map(\.name)))
        let session = ProfileSession(profileID: profile.id, directory: profileDirectory(profile.id), tabs: tabs, library: library)
        sessions[profile.id] = session
        session.selectsOpenedPage = { [weak self, weak session] newTab, opener in
            guard let self, let session else { return true }
            return pageOpened(newTab, from: opener, in: session)
        }
        watchDownloads(of: session)
        connectRouting(session)
        connectErrorPages(session)
        connectPasskeyNotice(session)
        connectFeatures(session)
        watchMedia(of: session)
        let enabled = enabledFeatures
        session.install(enabled)
        commandBar = nil
        profiles.add(profile)
        return profile
    }

    // MARK: Importing from other browsers

    /// The folder where a profile keeps its files, for an import to write them first.
    func filesDirectory(of id: Profile.ID) -> URL { profileDirectory(id) }

    /// Adds a profile whose files an import already wrote, without switching to it.
    func addImportedProfile(_ profile: Profile) { profiles.add(profile, activate: false) }

    // MARK: Favorites

    public var favorites: [Favorite] { session.library.favorites }
    public func isFavorite(_ id: Tab.ID) -> Bool { session.library.isFavorite(tabs.tab(id)?.url) }
    /// For many tabs at once, like the sidebar's rows.
    public var favoriteSites: FavoriteSites { session.library.favoriteSites }
    public func addFavorite(_ id: Tab.ID) { session.addFavorite(id) }
    public func removeFavorite(_ id: Favorite.ID) { session.removeFavorite(id) }
    public func moveFavorite(_ id: Favorite.ID, to index: Int) { session.moveFavorite(id, to: index) }
    public func moveFavorite(_ id: Favorite.ID, before other: Favorite.ID?) { session.moveFavorite(id, before: other) }
    /// The favorite whose tile holds this tab, if any.
    public func favorite(owning id: Tab.ID) -> Favorite? { session.library.favorite(owning: id) }
    /// Whether the tile shows as the page on screen.
    public func isShowing(_ favorite: Favorite) -> Bool { session.library.isShowing(favorite, selected: tabs.selected) }
    public func openFavorite(_ favorite: Favorite) {
        commandBar = nil
        session.openFavorite(favorite)
    }

    /// Takes a favorite's tab back to the page you saved.
    public func resetFavorite(_ favorite: Favorite) {
        commandBar = nil
        session.resetFavorite(favorite)
    }

    /// ⌘D: adds the current site to favorites, or removes it if it's there.
    public func toggleFavoriteForSelectedTab() {
        if let id = tabs.selectedID { toggleFavorite(id) }
    }

    /// Adds the tab's site to favorites, or removes it if it's there.
    public func toggleFavorite(_ id: Tab.ID) {
        if let favorite = favorites.first(where: { $0.matches(tabs.tab(id)?.url) }) {
            removeFavorite(favorite.id)
        } else {
            addFavorite(id)
        }
    }

    // MARK: Tabs

    /// ⌘T: the command bar, whose result opens in a new tab. No blank tab is created until you pick something.
    public func newTab() { openCommandBar(.newTab) }

    public func select(_ id: Tab.ID) {
        if renamingTabID != id { renamingTabID = nil }
        // A plain click ends picking several tabs, as in Finder.
        if !session.tabSelection.isEmpty { session.tabSelection.clear() }
        session.tabs.select(id)
        session.scheduleSave()
    }

    /// The tabs in the sidebar's list: every tab except those a favorite holds.
    public var listedTabs: [Tab] { session.listedTabs }
    /// The sidebar's tab rows top to bottom: folders grouped, collapsed folders' tabs left out.
    var sidebarTabIDs: [Tab.ID] { pinnedTabs.map(\.id) + unpinnedSidebarTabIDs }
    public func moveTab(_ id: Tab.ID, before other: Tab.ID?) { session.moveTab(id, before: other) }
    public func moveTab(_ id: Tab.ID, to index: Int) { session.moveTab(id, to: index) }
    /// Moves a tab to a place in the sidebar's list. Tabs held by favorites keep their own places.
    public func moveListedTab(_ id: Tab.ID, to index: Int) {
        var order = listedTabs.map(\.id)
        guard let from = order.firstIndex(of: id) else { return }
        order.remove(at: from)
        let to = min(max(index, 0), order.endIndex)
        order.insert(id, at: to)
        moveTab(id, before: to + 1 < order.count ? order[to + 1] : nil)
    }

    public func selectAdjacent(_ offset: Int) { session.tabs.selectAdjacent(offset: offset) }
    public func select(position: Int) { session.tabs.select(position: position) }
    /// Closes a tab. A person's close can be undone with ⌘Z (Edit › Undo Close Tab), like Safari;
    /// typing in a page after it comes first, as the undo stack is the window's.
    public func close(_ id: Tab.ID, undoable: Bool = true) {
        if renamingTabID == id { renamingTabID = nil }
        // A card about this tab has nothing left to show: stop its work too.
        if let card = featureCard, card.tabID == id { card.onClose?() }
        // A pinned tab stays: closing it takes it back to its page (docs/features/pinned-tabs.md).
        if session.leavePinned(id) { return }
        guard session.close(id), undoable, let undoManager else { return }
        undoManager.registerUndo(withTarget: session) { target in
            MainActor.assumeIsolated { target.reopenClosedTab(id) }
        }
        undoManager.setActionName(String(localized: "Close Tab"))
    }
    public func closeSelected() { if let id = tabs.selectedID { close(id) } }
    public func reopenClosedTab() { session.reopenClosedTab() }
    /// Whether `tabs.reopen` has a tab to bring back. Read it with `tabs`, which changes with it.
    public var canReopenClosedTab: Bool { session.canReopenClosedTab }

    // MARK: Split view

    /// Shows the selected tab beside `other`, or beside the tab used last. False if there is no second tab.
    @discardableResult
    public func openSplit(with other: Tab.ID? = nil) -> Bool {
        let opened = session.tabs.openSplit(with: other)
        if opened { session.scheduleSave() }
        return opened
    }

    public func closeSplit() {
        session.tabs.closeSplit()
        session.scheduleSave()
    }

    public func swapSplit() {
        session.tabs.swapSplit()
        session.scheduleSave()
    }

    /// Adds `other` (or the tab used last) to the split on screen at `position`, or starts one.
    /// False when the split already has four tabs or there is no other tab.
    @discardableResult
    public func addToSplit(_ other: Tab.ID? = nil, position: Int? = nil) -> Bool {
        let added = session.tabs.addToSplit(other, position: position)
        if added { session.scheduleSave() }
        return added
    }

    /// Moves divider `divider` (1 is between the first two tabs) to `position` across the page, 0 to 1.
    public func resizeSplit(divider: Int, to position: Double) {
        guard session.tabs.resizeSplit(divider: divider, to: position) else { return }
        session.scheduleSave()
    }

    /// Every tab of the split the same width.
    public func equalizeSplit() {
        session.tabs.equalizeSplit()
        session.scheduleSave()
    }

    public func move(_ id: Tab.ID, to index: Int) {
        session.tabs.move(id, to: index)
        session.scheduleSave()
    }

    /// Opens what the user typed in the selected tab, or in a new one if there is none.
    public func go(to text: String) {
        if let url = settings.searchShortcuts.url(for: text) {
            if !openInRuleProfile(url) { session.open(url, inNewTab: false) }
            return
        }
        guard let url = AddressInput.url(for: text, searchEngine: settings.searchEngine) else { return }
        // Searches stay in this profile, even when the search engine's site has a rule.
        if url != settings.searchEngine.url(for: text), openInRuleProfile(url) { return }
        session.open(url, inNewTab: false)
    }

    /// Opens a new tab, in the profile a site rule names if there is one.
    /// `app`: the bundle id of the app that handed the link over, for its profile rule.
    public func openInNewTab(_ url: URL, fromApp app: String? = nil) {
        if openInRuleProfile(url, app: app) { return }
        session.open(url, inNewTab: true)
    }

    // MARK: Command bar

    public func openCommandBar(_ mode: CommandBarState.Mode) {
        let mode = tabs.isEmpty && mode == .currentTab ? .newTab : mode
        let text = mode == .currentTab ? (tabs.selected?.url?.absoluteString ?? "") : (commandBarDraft.text() ?? "")
        commandBarText = text
        assistant.cancel()
        assistant.refreshAvailability()
        commandBarIndex = nil
        commandBar = CommandBarState(mode: mode, initialText: text)
        prewarmSearchByMeaning()
    }

    /// Closes the command bar without opening anything. What was typed in ⌘T comes back if it
    /// opens again within a minute.
    public func dismissCommandBar() {
        assistant.cancel()
        if commandBar?.mode == .newTab { commandBarDraft.keep(commandBarText) }
        commandBar = nil
        commandBarIndex = nil
    }

    /// Sites typing in ⌘T completes to: this window's history and open tabs. Built off the main
    /// thread when the bar opens, so neither opening it nor the first key waits for it.
    public func addressCompletion() async -> AddressCompletion {
        let history = session.history.entries
        let open = tabs.tabs.compactMap(\.url)
        return await Task.detached(priority: .userInitiated) { AddressCompletion(history: history, openPages: open) }.value
    }

    /// The command bar's field, as typed, so a dismissed ⌘T can keep it.
    public func commandBarTextChanged(_ text: String) { commandBarText = text }

    public func suggestions(for text: String) -> [CommandSuggestion] {
        if commandBar?.mode == .recentlyClosed { return CommandBarSearch.closedTabs(matching: text, in: session.recentlyClosedTabs) }
        if commandBar?.mode == .archived { return CommandBarSearch.archivedTabs(matching: text, in: session.archivedTabs) }
        let found = addingAsk(to: searchSuggestions(for: text), for: text)
        guard let watch = typedWatchSuggestion(for: text) else { return found }
        return [watch] + found
    }

    private func searchSuggestions(for text: String) -> [CommandSuggestion] {
        let tabList = tabs
        let closed = session.recentlyClosedTabs
        let archived = session.archivedTabs
        // Nothing typed lists recent tabs and the pages you visit most: nothing to fold.
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CommandBarSearch.suggestions(for: text, tabs: tabList.tabs, excluding: tabList.selectedID, history: session.history, closed: closed)
        }
        let shortcuts = settings.searchShortcuts
        // Without the bar open (agents, the smoke test) there's no typing to reuse the folded text for.
        var results = commandBar == nil
            ? CommandBarSearch.suggestions(for: text, tabs: tabList.tabs, excluding: tabList.selectedID, commands: commandEntries,
                                           history: session.history, closed: closed, archived: archived, shortcuts: shortcuts)
            : CommandBarSearch.suggestions(for: text, in: currentCommandBarIndex(), closed: closed, archived: archived, shortcuts: shortcuts)
        // Typed a question: offer to ask the page, right after the best match.
        if AssistantQuestion.looksLikeQuestion(text), commandEntries.contains(where: { $0.invocation.id == .aiAsk }),
           let ask = AssistantQuestion.suggestion(for: text, in: commands) {
            results.insert(.command(ask), at: min(1, results.count))
        }
        return results
    }

    /// Folds tab, history and command text once per open of the bar. Tabs or history that change
    /// while it's open (a title arriving) are folded again; the commands are kept.
    private func currentCommandBarIndex() -> CommandBarIndex {
        let tabList = tabs
        let history = session.history
        let index: CommandBarIndex
        if let cached = commandBarIndex, commandBarIndexProfile == profiles.activeID {
            if cached.isCurrent(tabs: tabList.tabs, excluding: tabList.selectedID, history: history) { return cached }
            index = cached.updating(tabs: tabList.tabs, excluding: tabList.selectedID, history: history)
        } else {
            index = CommandBarIndex(tabs: tabList.tabs, excluding: tabList.selectedID, commands: commandEntries, history: history)
        }
        commandBarIndex = index
        commandBarIndexProfile = profiles.activeID
        return index
    }

    public func perform(_ suggestion: CommandSuggestion) {
        // Asking keeps the bar open: it shows the model thinking, then what will happen.
        if case .ask(let text) = suggestion { return startAsk(text) }
        let newTab = (commandBar?.mode ?? .newTab) == .newTab
        commandBar = nil
        commandBarDraft.clear()
        switch suggestion {
        case .switchToTab(let id, _, _):
            select(id)
        case .reopenTab(let id, _, _):
            session.reopenClosedTab(id)
        case .restoreArchived(let id, _, _):
            session.restoreArchived(id)
        case .open(let url), .history(let url, _):
            if openInRuleProfile(url) { return }
            session.open(url, inNewTab: newTab)
        case .related(let url, _, let tab):
            if let tab, tabs.tab(tab) != nil {
                select(tab)
            } else if !openInRuleProfile(url) {
                session.open(url, inNewTab: newTab)
            }
        case .search(let query):
            if let url = settings.searchEngine.url(for: query) { session.open(url, inNewTab: newTab) }
        case .searchSite(let shortcut, let query):
            // A site's own search is a visit to that site, so its profile rule applies.
            guard let url = shortcut.url(for: query), !openInRuleProfile(url) else { return }
            session.open(url, inNewTab: newTab)
        case .command(let entry):
            confirmThenPerform(entry.invocation)
        case .ask:
            break
        }
    }

    // MARK: Persistence

    /// Saves every profile and waits until it's on disk: for quitting, closing the window and restarting.
    public func saveNow() {
        for session in sessions.values {
            session.saveNow(capturingAll: true)
            session.semantic.saveNow()
        }
        BackgroundFileWriter.shared.flush()
    }
}

public struct Toast: Equatable, Sendable, Identifiable {
    public let id = UUID()
    public var text: String
    public var symbol: String
    /// The button on the toast, like "Undo". Nil for a toast that only says something.
    public var actionTitle: String?
}

public struct CommandBarState: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        /// ⌘T: results open in a new tab.
        case newTab
        /// ⌘L or a click on the address: results replace the current page.
        case currentTab
        /// `tabs.recentlyClosed`: only the closed tabs, to reopen one.
        case recentlyClosed
        /// `tabs.restoreArchived`: only the Archive, to open one again.
        case archived
    }

    public var mode: Mode
    public var initialText: String
}

// MARK: - What features may ask of the browser

extension BrowserModel: FeatureHost {
    public func isEnabled(featureID: String) -> Bool {
        features.first { $0.id == featureID }.map { isEnabled($0) } ?? false
    }

    /// Nil while private, so features never remember a private page's site. For an agent's
    /// command, the agent's own tab: never the user's (AGT3-2).
    public var currentURL: URL? {
        if CommandCaller.agent != nil { return commandPageURL }
        return isPrivate ? nil : tabs.selected?.url
    }

    public func reloadCurrentPage() { selectedPage?.reload() }

    public func reinstallFeatures() { applyFeatures() }

    public func evaluateInCurrentPage(_ functionBody: String, in world: WKContentWorld) async throws -> String? {
        guard let page = selectedPage else { throw CommandError.unavailable("No page is open.") }
        return try await page.runScript(functionBody, in: world)
    }

    public func setBadge(_ badge: PageBadge?, featureID: String, for webView: WKWebView) {
        guard let tab = sessions.values.lazy.compactMap({ $0.tabID(of: webView) }).first,
              pageBadges[tab]?[featureID] != badge else { return }
        var badges = pageBadges[tab] ?? [:]
        badges[featureID] = badge
        pageBadges[tab] = badges.isEmpty ? nil : badges
    }

    public func pageBadge(featureID: String) -> PageBadge? {
        tabs.selectedID.flatMap { pageBadges[$0]?[featureID] }
    }

    /// The badges of the tab the user is looking at, in a stable order.
    public var selectedPageBadges: [PageBadge] {
        guard let id = tabs.selectedID, let badges = pageBadges[id] else { return [] }
        return badges.sorted { $0.key < $1.key }.map(\.value)
    }

    public func runInCurrentPage(_ script: String, in world: WKContentWorld) async -> String? {
        await selectedPage?.pageValue(script, in: world)
    }

    public func runInEveryPage(_ script: String, in world: WKContentWorld) {
        for page in sessions.values.flatMap(\.awakePages) {
            Task { _ = await page.pageValue(script, in: world) }
        }
    }

    public func storageDirectory(featureID: String) -> URL {
        let url = directory.appendingPathComponent("Features", isDirectory: true).appendingPathComponent(featureID, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public var activeProfileID: Profile.ID { profiles.activeID }

    public func pages(in profileID: Profile.ID) -> [FeaturePage] {
        guard let session = sessions[profileID] else { return [] }
        let selected = session.tabs.selectedID
        return session.tabs.tabs.map { tab in
            FeaturePage(id: tab.id, url: tab.url, title: tab.displayTitle, isSelected: tab.id == selected,
                        isLoading: session.pageModels[tab.id]?.state.isLoading ?? false, webView: session.awakePage(tab.id)?.webView)
        }
    }

    @discardableResult
    public func openTab(_ url: URL, in profileID: Profile.ID, selected: Bool) -> FeaturePage? {
        guard profiles.profile(profileID) != nil else { return nil }
        let session = self.session(for: profileID)
        let id: Tab.ID
        if selected {
            if profileID != profiles.activeID { switchProfile(to: profileID) }
            id = session.tabs.open(Tab(url: url), after: session.tabs.selectedID)
            session.scheduleSave()
        } else {
            id = session.openInBackground(url, after: session.tabs.selectedID)
        }
        _ = session.page(for: id)
        return pages(in: profileID).first { $0.id == id }
    }

    public func selectTab(_ id: Tab.ID) {
        guard let held = sessionHolding(id) else { return }
        if held.profileID != profiles.activeID { switchProfile(to: held.profileID) }
        held.session.tabs.select(id)
        held.session.scheduleSave()
    }

    public func closeTab(_ id: Tab.ID) {
        guard let session = sessionHolding(id)?.session, !session.leavePinned(id) else { return }
        session.close(id)
    }

    public func load(_ url: URL, inTab id: Tab.ID) { sessionHolding(id)?.session.load(url, in: id) }

    public func wake(_ id: Tab.ID) -> WKWebView? { sessionHolding(id)?.session.page(for: id).webView }

    private func sessionHolding(_ tab: Tab.ID) -> (profileID: Profile.ID, session: ProfileSession)? {
        sessions.first { $0.value.tabs.tab(tab) != nil }.map { ($0.key, $0.value) }
    }

    /// Lets features configure the profile's new pages and follow its tabs.
    func connectFeatures(_ session: ProfileSession) {
        let profileID = session.profileID
        session.configurePage = { [weak self] configuration in
            guard let self else { return }
            for feature in features where isEnabled(feature) { feature.configure(configuration, profileID: profileID) }
        }
        session.onPagesChange = { [weak self] in self?.notePagesChanged(in: profileID) }
    }

    /// Tells features once per turn of the run loop, however many changes came.
    private func notePagesChanged(in profileID: Profile.ID) {
        let first = pendingPageChanges.isEmpty
        pendingPageChanges.insert(profileID)
        guard first else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let changed = pendingPageChanges
            pendingPageChanges = []
            for id in changed {
                for feature in features where isEnabled(feature) { feature.pagesDidChange(in: id) }
            }
        }
    }
}
