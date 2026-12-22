import BrowserCore
import FeatureKit
import Foundation
import Observation
import WebEngine
import WebKit

/// One profile's live state: its tabs, its pages and its own website data store.
/// Pages are created lazily, so restored tabs cost nothing until you open them.
@MainActor
@Observable
public final class ProfileSession {
    public let profileID: Profile.ID
    /// A private session: nothing is read from or written to disk, site data lives in a
    /// non-persistent store, no history is kept and notifications are refused.
    public let isEphemeral: Bool
    public var tabs: TabList {
        didSet {
            // Opening a live folder's new item takes its dot away (`LiveFolders.swift`).
            if tabs.selectedID != oldValue.selectedID, let id = tabs.selectedID { tabs.markLiveTabSeen(id) }
            onPagesChange?()
        }
    }
    /// Each awake tab's live page, one observed object a tab, so a page's change redraws only the
    /// views showing that tab (AR-05). The dictionary changes only when a page starts or ends.
    public private(set) var pageModels: [Tab.ID: PageModel] = [:]
    /// Sidebar tabs picked with ⌘-click or ⇧-click, to close or move together. Empty most of the time.
    public internal(set) var tabSelection = TabSelection()
    public private(set) var library: ProfileLibrary {
        didSet { if library != oldValue, !isEphemeral { libraryStore.save(library, with: writer) } }
    }

    /// Pages visited in this profile, kept only on this Mac. Read in the background at launch
    /// (`startHistoryLoad`), so it's briefly empty; whatever must see all of it calls `loadedHistory()`.
    public private(set) var history = BrowsingHistory()
    /// History.json was read, or there's none to read (a private session, a cleared history).
    @ObservationIgnored private var historyLoaded = false
    @ObservationIgnored private var historyLoad: Task<Void, Never>?
    /// Visits recorded before History.json was read, recorded again on top of it.
    @ObservationIgnored private var visitsWhileLoading: [(url: URL, title: String, date: Date)] = []

    @ObservationIgnored private var pages: [Tab.ID: PageController] = [:]
    /// Sleeping tabs' `sessionStorage`, in memory only, put back when they wake.
    @ObservationIgnored private var sessionStorageSnapshots: [Tab.ID: SessionStorageSnapshot] = [:]
    /// Static copies of sleeping tabs' pages, shown when they're opened again.
    @ObservationIgnored let sleepingCopies: SleepingCopies
    /// Tabs ⇧⌘T can bring back, saved with the session so they outlive a relaunch.
    @ObservationIgnored private var recentlyClosed = RecentlyClosedTabs() {
        didSet { recentlyClosedChanged = true }
    }
    @ObservationIgnored private var recentlyClosedChanged = false
    @ObservationIgnored private let recentlyClosedStore: JSONFileStore<RecentlyClosedTabs>
    /// Tabs that closed themselves after going unused, shown at the bottom of the sidebar.
    public private(set) var tabArchive: TabArchive {
        didSet { if tabArchive != oldValue, !isEphemeral { archiveStore.save(tabArchive, with: writer) } }
    }
    @ObservationIgnored private let archiveStore: JSONFileStore<TabArchive>
    @ObservationIgnored let dataStore: WKWebsiteDataStore
    /// Sign-ins of their own inside this profile; a tab names one with `containerID`.
    public private(set) var containers: ContainerList {
        didSet { if containers != oldValue, !isEphemeral { containersStore.save(containers, with: writer) } }
    }
    @ObservationIgnored private let containersStore: JSONFileStore<ContainerList>
    /// Searches ⌘T learned from sites' own search boxes. None in a private window; cleared with the history.
    public private(set) var siteSearches: SiteSearches {
        didSet { if siteSearches != oldValue, !isEphemeral { siteSearchesStore.save(siteSearches, with: writer) } }
    }
    @ObservationIgnored private let siteSearchesStore: JSONFileStore<SiteSearches>
    /// Each container's WebKit store, made on first use. A private window's live only in memory.
    @ObservationIgnored private var containerStores: [TabContainer.ID: WKWebsiteDataStore] = [:]
    /// The profile's proxy and its password, on its store and every container's (`useProxy`).
    @ObservationIgnored private var proxy: (setting: ProfileProxy, password: String?)?
    /// Shared by every page of the profile, so features apply to all of them.
    @ObservationIgnored let userContentController = WKUserContentController()
    @ObservationIgnored private let directory: URL
    @ObservationIgnored private let sessionStore: JSONFileStore<TabList>
    /// Back and forward history of each tab, so Back works after a restart or a nap.
    /// One file a tab, read when its page is created and written only when it changed.
    @ObservationIgnored private var tabHistories: TabHistoryJournal
    /// Awake pages whose state changed since the last save, so only their history is read again.
    @ObservationIgnored private var changedPages: Set<Tab.ID> = []
    /// Every file of the profile is written off the main thread, and on quit by `BrowserModel.saveNow()`.
    @ObservationIgnored private let writer = BackgroundFileWriter.shared
    @ObservationIgnored private let libraryStore: JSONFileStore<ProfileLibrary>
    @ObservationIgnored private let historyStore: JSONFileStore<BrowsingHistory>
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// What each site of this profile may use. Profiles keep their own, like their sign-ins.
    public private(set) var permissions: SitePermissionStore {
        didSet { if permissions != oldValue, !isEphemeral { permissionsStore.save(permissions, with: writer) } }
    }
    @ObservationIgnored private let permissionsStore: JSONFileStore<SitePermissionStore>
    /// How big each site of this profile shows. A private window remembers it until it closes.
    public private(set) var zooms: SiteZoomStore {
        didSet { if zooms != oldValue, !isEphemeral { zoomStore.save(zooms, with: writer) } }
    }
    @ObservationIgnored private let zoomStore: JSONFileStore<SiteZoomStore>
    /// Tabs you muted, while the app runs, so a tab that sleeps and wakes up stays quiet.
    @ObservationIgnored private var mutedTabs: Set<Tab.ID> = []
    /// Choices made in a prompt without "Remember", kept until the app quits so a page can't ask again and again.
    @ObservationIgnored private var unsavedDenials: Set<String> = []
    /// Location and notification requests made without a click, waiting behind the address icon.
    @ObservationIgnored let quietRequests = QuietPermissionRequests()
    /// Pop-ups pages tried to open without a click, for the icon by the address. In memory only.
    private(set) var blockedPopUps = BlockedPopUpList()
    /// Gives pages `Notification`; see WebNotifications.swift.
    @ObservationIgnored let notifications = NotificationBridge()
    /// Copies pages' console lines into `consoleLogs`, for `page.console`.
    @ObservationIgnored let console = ConsoleBridge()
    /// Each tab's latest console lines, in memory only.
    @ObservationIgnored private(set) var consoleLogs: [Tab.ID: ConsoleLog] = [:]
    /// Console errors since each tab's page last started loading, for developer mode's count by
    /// the address: a reload after a fix starts again at 0. Observed, unlike the log.
    private(set) var consoleErrorCounts: [Tab.ID: Int] = [:]
    @ObservationIgnored private var historySaveTask: Task<Void, Never>?
    /// Asked when a page opens another (target=_blank, window.open): whether to show the new tab.
    /// The model keeps agents' popups in the background.
    @ObservationIgnored var selectsOpenedPage: ((_ newTab: Tab.ID, _ opener: Tab.ID) -> Bool)?
    /// A page of this profile started a download. Set by the model.
    @ObservationIgnored var onDownload: ((WKDownload, Tab.ID) -> Void)?
    /// A web view that never shows, for downloads started by address, with the profile's sign-ins.
    @ObservationIgnored private var downloader: WKWebView?
    /// Opens a clicked link in another profile when a site rule says so. True if it did.
    @ObservationIgnored var routeLink: ((URL, Tab.ID) -> Bool)?
    /// Lets features adjust a new page's configuration (extensions). Set by the model.
    @ObservationIgnored var configurePage: ((WKWebViewConfiguration) -> Void)?
    /// Tabs or pages changed, for features that follow tabs. Set by the model.
    @ObservationIgnored var onPagesChange: (() -> Void)?
    /// Search by meaning for this profile's pages.
    @ObservationIgnored let semantic: SemanticIndexer
    /// A tab started or stopped making sound. Set by the model, for the media keys.
    @ObservationIgnored var onSoundChange: ((Tab.ID, Bool) -> Void)?
    /// A secondary button of an error page was clicked (Go Back, Search). Set by the model, which runs its command.
    @ObservationIgnored var onErrorAction: ((ErrorPageAction, Tab.ID) -> Void)?
    /// A site's passkey request failed and the person should hear why. Set by the model; true when it told them.
    @ObservationIgnored var onPasskeyNotice: ((Tab.ID) -> Bool)?
    @ObservationIgnored private var passkeyNotice = PasskeyNotice()
    /// A page on screen reloaded after its web process ended. Set by the model, which says so.
    @ObservationIgnored var onReloadAfterCrash: ((Tab.ID) -> Void)?

    init(profileID: Profile.ID, directory: URL, tabs initial: TabList? = nil, library initialLibrary: ProfileLibrary? = nil, isEphemeral: Bool = false) {
        self.profileID = profileID
        self.directory = directory
        self.isEphemeral = isEphemeral
        sleepingCopies = SleepingCopies(profileID: profileID, isEphemeral: isEphemeral)
        sessionStore = JSONFileStore(url: directory.appendingPathComponent("Session.json"), prettyPrinted: false)
        tabHistories = TabHistoryJournal(folder: TabHistoryFolder(profileDirectory: directory), writer: .shared, readsSaved: initial == nil && !isEphemeral)
        libraryStore = JSONFileStore(url: directory.appendingPathComponent("Library.json"))
        historyStore = JSONFileStore(url: directory.appendingPathComponent("History.json"), prettyPrinted: false)
        semantic = SemanticIndexer(directory: directory, isPrivate: isEphemeral)
        permissionsStore = JSONFileStore(url: directory.appendingPathComponent("Permissions.json"))
        zoomStore = JSONFileStore(url: directory.appendingPathComponent("Zoom.json"))
        archiveStore = JSONFileStore(url: directory.appendingPathComponent("Archive.json"), prettyPrinted: false)
        containersStore = Self.containersStore(in: directory)
        siteSearchesStore = JSONFileStore(url: directory.appendingPathComponent("SiteSearches.json"))
        recentlyClosedStore = JSONFileStore(url: directory.appendingPathComponent("RecentlyClosed.json"), prettyPrinted: false)
        if isEphemeral {
            historyLoaded = true
            dataStore = WKWebsiteDataStore.nonPersistent()
            tabs = initial ?? TabList()
            library = initialLibrary ?? ProfileLibrary()
            permissions = SitePermissionStore()
            zooms = SiteZoomStore()
            tabArchive = TabArchive()
            containers = ContainerList()
            siteSearches = SiteSearches()
        } else {
            dataStore = WKWebsiteDataStore(forIdentifier: profileID)
            let saved = initial ?? sessionStore.load() ?? TabList()
            // Some tabs couldn't be read (a newer Koru's save, a damaged entry): keep the file as it was.
            if initial == nil, saved.unreadableOnLoad > 0 { sessionStore.keepCopy() }
            tabs = saved
            library = initialLibrary ?? libraryStore.load() ?? ProfileLibrary()
            permissions = permissionsStore.load() ?? SitePermissionStore()
            zooms = zoomStore.load() ?? SiteZoomStore()
            tabArchive = archiveStore.load() ?? TabArchive()
            containers = containersStore.load() ?? ContainerList()
            siteSearches = siteSearchesStore.load() ?? SiteSearches()
            if initial == nil, let saved = recentlyClosedStore.load() {
                recentlyClosed = saved.restorable(openTabs: Set(tabs.tabs.map(\.id)), containers: Set(containers.containers.map(\.id)))
            }
            if initial != nil { scheduleSave() }
            if let initialLibrary { libraryStore.save(initialLibrary, with: writer) }
        }
        library.dropMissingTabs(in: tabs)
        connectNotifications()
        console.installHandler(in: userContentController)
        console.onEntry = { [weak self] entry, webView in
            guard let self, let tab = tabID(of: webView) else { return }
            consoleLogs[tab, default: ConsoleLog()].record(entry)
            if entry.level == .error { consoleErrorCounts[tab, default: 0] += 1 }
        }
        PageController.installAgentTools(in: userContentController)
        semantic.history = { [weak self] in self?.loadedHistory() ?? BrowsingHistory() }
        semantic.openTabs = { [weak self] in self?.tabs.tabs ?? [] }
        PageController.installPageSignals(in: userContentController)
        PageController.installErrorActions(in: userContentController)
        PageController.installPopUpWatch(in: userContentController)
        PageController.installPasskeyFallback(in: userContentController)
        sleepingCopies.isAsleep = { [weak self] id in
            guard let self else { return false }
            return tabs.tab(id) != nil && pages[id] == nil
        }
        if !isEphemeral { startHistoryLoad() }
    }

    func clearConsole(_ id: Tab.ID) {
        consoleLogs[id] = nil
        consoleErrorCounts[id] = nil
    }

    // MARK: Pages

    var selectedPage: PageController? { tabs.selectedID.map { page(for: $0) } }

    /// The live page for a tab, created (and loaded) on first use. `forAgents`: not throttled
    /// while off screen (see `WebEngine.makeConfiguration`).
    func page(for id: Tab.ID, forAgents: Bool = false) -> PageController {
        if let page = pages[id] { return page }
        let configuration = WebEngine.makeConfiguration(dataStore: dataStore, userContentController: userContentController, forAgents: forAgents)
        configurePage?(configuration)
        // After the features: extensions start with the profile's own store, then a container's
        // tab swaps in its store, so its sign-ins stay apart.
        if let container = tabs.tab(id)?.containerID { configuration.websiteDataStore = dataStore(forContainer: container) }
        let page = PageController(configuration: configuration)
        adopt(page, for: id)
        sleepingCopies.wake(id, onScreen: tabs.visibleIDs.contains(id))
        let url = tabs.tab(id)?.url
        if mutedTabs.contains(id) { page.setMuted(true) }
        page.zoom = zooms.zoom(for: SitePermissionStore.site(of: url))
        if let snapshot = sessionStorageSnapshots.removeValue(forKey: id) {
            let expiry = Date().addingTimeInterval(SessionStorageSnapshot.restoreWindow)
            userContentController.addUserScript(WKUserScript(source: snapshot.restoreScript(expiresAt: expiry), injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        }
        if let saved = tabHistories.state(for: id) {
            page.restore(saved, fallback: url)
        } else if let url {
            page.load(url)
        }
        return page
    }

    private func adopt(_ page: PageController, for id: Tab.ID) {
        pages[id] = page
        onPagesChange?()
        page.onStateChange = { [weak self] state in
            guard let self else { return }
            changedPages.insert(id)
            pageDidChange(id, state)
        }
        page.onPermissionRequest = { [weak self, weak page] request in
            guard let self, let page else { return false }
            return await decide(request, in: page.webView)
        }
        page.siteDecision = { [weak self] permission, site in self?.decision(permission, for: site) ?? .ask }
        page.onDownload = { [weak self] download in self?.onDownload?(download, id) }
        page.onBackgroundTermination = { [weak self] in self?.discardPage(id) }
        page.onSearchSubmit = { [weak self] form in
            guard let self, !isEphemeral else { return }
            siteSearches.learn(form)
        }
        page.opensLinkElsewhere = { [weak self] url in self?.routeLink?(url, id) ?? false }
        page.onLoadFinished = { [weak self, weak page] in
            guard let self, let page else { return }
            semantic.pageLoaded(page)
        }
        page.onClose = { [weak self] in
            guard let self, !leavePinned(id, reloadingIfShown: false) else { return }
            close(id)
        }
        page.onPopUpBlocked = { [weak self, weak page] url in
            guard let self, let page else { return }
            blockedPopUps.add(url, tab: id, pageSite: SitePermissionStore.site(of: page.webView.url))
        }
        page.onErrorAction = { [weak self] action in self?.onErrorAction?(action, id) }
        page.onPasskeyFailure = { [weak self, weak page] in
            guard let self, let page, let site = SitePermissionStore.site(of: page.webView.url),
                  passkeyNotice.mayShow(for: site), onPasskeyNotice?(id) == true else { return }
            passkeyNotice.shown(for: site)
        }
        page.onReloadAfterCrash = { [weak self] in self?.onReloadAfterCrash?(id) }
        page.onOpenNewPage = { [weak self] newPage, inBackground in

            guard let self else { return }
            // The new page shares the opener's configuration, so it keeps the opener's container.
            let tab = Tab(containerID: tabs.tab(id)?.containerID)
            adopt(newPage, for: tab.id)
            newPage.onClose = { [weak self] in self?.closePopup(tab.id, returningTo: id) }
            let selecting = selectsOpenedPage?(tab.id, id) ?? true
            tabs.open(tab, openedBy: id, selecting: !inBackground && selecting)
            scheduleSave()
        }
    }

    /// A popup closed itself, like a sign-in window when it's done: back to the page that opened it.
    private func closePopup(_ id: Tab.ID, returningTo opener: Tab.ID) {
        let wasSelected = tabs.selectedID == id
        close(id)
        if wasSelected, tabs.tab(opener) != nil { tabs.select(opener) }
    }

    private func pageDidChange(_ id: Tab.ID, _ state: PageState) {
        let previous = pageModels[id]?.state
        if let icon = state.iconURL, icon != previous?.iconURL {
            FaviconStore.shared.update(icon, for: state.url, keepsOnDisk: !isEphemeral)
        }
        if let model = pageModels[id] { model.update(state) } else { pageModels[id] = PageModel(state) }
        // A load or reload starts the console error count again.
        if state.isLoading, previous?.isLoading != true, consoleErrorCounts[id] != nil { consoleErrorCounts[id] = nil }
        // A new site opens at the zoom it was left at.
        let site = SitePermissionStore.site(of: state.url)
        if site != SitePermissionStore.site(of: previous?.url) {
            pages[id]?.zoom = zooms.zoom(for: site)
            quietRequests.leave(id, to: site)
            if blockedPopUps.entries.contains(where: { $0.tab == id }) { blockedPopUps.leave(id, to: site) }
        }
        let wasPlaying = previous?.isPlayingSound ?? false
        if state.isPlayingSound != wasPlaying { onSoundChange?(id, state.isPlayingSound) }
        // Progress ticks arrive dozens of times a load. Write the tab list, history and the
        // session only when the address or title changed, so a tick doesn't redraw every
        // sidebar row or save the session again (see docs/audits/PERFORMANCE_AUDIT.md, P2).
        if let tab = tabs.tab(id) {
            let url = state.url ?? tab.url
            let title = state.title.isEmpty ? tab.title : state.title
            if url != tab.url || title != tab.title {
                tabs.update(id) { tab in
                    tab.url = url
                    tab.title = title
                }
                scheduleSave()
            }
        }
        let navigated = previous?.url != state.url || previous?.title != state.title || previous?.isLoading != state.isLoading
        if navigated { onPagesChange?() }
        if navigated, !isEphemeral, let url = state.url, !state.isLoading || !state.title.isEmpty {
            let now = Date()
            history.record(url, title: state.title, at: now)
            if !historyLoaded { visitsWhileLoading.append((url: url, title: state.title, date: now)) }
            scheduleHistorySave()
        }
    }

    /// Forgets a site search ⌘T learned (`searchShortcuts.remove`). False when it has none with this keyword.
    func forgetSiteSearch(_ keyword: String) -> Bool {
        siteSearches.forget(keyword)
    }

    // MARK: Containers

    static func containersStore(in directory: URL) -> JSONFileStore<ContainerList> {
        JSONFileStore(url: directory.appendingPathComponent("Containers.json"))
    }

    /// The WebKit store for a container's tabs, or the profile's own for nil. A tab whose container
    /// was removed still gets a store of its own, never the profile's sign-ins.
    func dataStore(forContainer id: TabContainer.ID?) -> WKWebsiteDataStore {
        guard let id else { return dataStore }
        if let store = containerStores[id] { return store }
        let store = isEphemeral ? WKWebsiteDataStore.nonPersistent() : WKWebsiteDataStore(forIdentifier: id)
        if let proxy { WebEngine.apply(proxy.setting, password: proxy.password, to: store) }
        containerStores[id] = store
        return store
    }

    /// Sends the profile's pages and its containers' through `setting`, or the Mac's own network
    /// settings for nil. Called before the first page loads, and again when the proxy changes.
    func useProxy(_ setting: ProfileProxy?, password: String?) {
        proxy = setting.map { (setting: $0, password: password) }
        for store in [dataStore] + Array(containerStores.values) {
            WebEngine.apply(setting, password: password, to: store)
        }
    }

    /// The profile's store and every container's, for clearing website data.
    var allDataStores: [WKWebsiteDataStore] {
        [dataStore] + containers.containers.map { dataStore(forContainer: $0.id) }
    }

    /// The container `tabs.openInContainer` asked for, made now if it's new.
    func resolveContainer(_ key: String?) -> (container: TabContainer, isNew: Bool) {
        var list = containers
        let resolved = list.resolve(key, base: String(localized: "Container"))
        containers = list
        return resolved
    }

    /// Opens a tab in a container, below the current one, and starts loading it.
    func open(_ url: URL, inContainer container: TabContainer.ID) -> Tab.ID {
        let id = tabs.open(Tab(url: url, containerID: container), after: tabs.selectedID)
        _ = page(for: id)
        scheduleSave()
        return id
    }

    /// Forgets a container: closes its tabs and lets go of its store. Answers the closed tabs.
    func removeContainer(_ id: TabContainer.ID) -> [Tab.ID] {
        var list = containers
        guard list.remove(id) != nil else { return [] }
        containers = list
        let closing = tabs.tabs.filter { $0.containerID == id }.map(\.id)
        for tab in closing { _ = close(tab) }
        // Closed tabs must not come back with ⇧⌘T into a store that is about to be deleted.
        recentlyClosed.removeAll(inContainer: id)
        containerStores[id] = nil
        return closing
    }

    /// The hidden web view `downloads.start` uses.
    var downloadWebView: WKWebView {
        if let downloader { return downloader }
        let webView = WKWebView(frame: .zero, configuration: WebEngine.makeConfiguration(dataStore: dataStore, userContentController: WKUserContentController()))
        downloader = webView
        return webView
    }

    /// Reloads the open pages whose host passes `matches`, after their site data was cleared.
    func reloadPages(where matches: (String) -> Bool) {
        for page in pages.values {
            guard let host = page.webView.url?.host?.lowercased(), matches(host) else { continue }
            page.webView.reload()
        }
    }

    // MARK: Mute and zoom

    func isMuted(_ id: Tab.ID) -> Bool { mutedTabs.contains(id) }

    /// Mutes or unmutes a tab, awake or asleep. False when this Mac's WebKit can't.
    func setMuted(_ muted: Bool, tab id: Tab.ID) -> Bool {
        guard PageController.canMute else { return false }
        if muted { mutedTabs.insert(id) } else { mutedTabs.remove(id) }
        pages[id]?.setMuted(muted)
        return true
    }

    /// Sets a tab's zoom and remembers it for its site, so every tab of the site follows.
    /// A page without a site, like a file, changes alone.
    func setZoom(_ zoom: Double, in id: Tab.ID) {
        let page = page(for: id)
        guard let site = SitePermissionStore.site(of: page.state.url) else {
            page.zoom = zoom
            return
        }
        zooms.set(zoom, for: site)
        let level = zooms.zoom(for: site)
        for open in pages.values where SitePermissionStore.site(of: open.state.url) == site { open.zoom = level }
    }

    // MARK: History

    /// Reads History.json off the main thread, so launch doesn't decode up to 5,000 pages before
    /// the first window (docs/audits/PERFORMANCE_AUDIT.md, P15).
    private func startHistoryLoad() {
        let store = historyStore
        historyLoad = Task { [weak self] in
            let loaded = await Task.detached(priority: .userInitiated) { store.load() }.value
            guard !Task.isCancelled else { return }
            self?.finishHistoryLoad(loaded)
        }
    }

    private func finishHistoryLoad(_ loaded: BrowsingHistory?) {
        guard !historyLoaded else { return }
        historyLoaded = true
        historyLoad?.cancel()
        historyLoad = nil
        var full = loaded ?? BrowsingHistory()
        for visit in visitsWhileLoading { full.record(visit.url, title: visit.title, at: visit.date) }
        visitsWhileLoading = []
        history = full
    }

    /// The whole history, read from disk here if the background read hasn't finished yet: for
    /// what would be wrong with part of it (searching it for an agent, clearing, saving, importing).
    func loadedHistory() -> BrowsingHistory {
        if !historyLoaded { finishHistoryLoad(historyStore.load()) }
        return history
    }

    func clearHistory() {
        // What's on disk goes too: the background read, if still running, is dropped.
        historyLoaded = true
        historyLoad?.cancel()
        historyLoad = nil
        visitsWhileLoading = []
        history.clear()
        semantic.clear()
        siteSearches.clear()
        // Closed tabs are pages you visited: they go with the history, from disk too.
        recentlyClosed.removeAll()
        historySaveTask?.cancel()
        historySaveTask = nil
        guard !isEphemeral else { return }
        saveHistory()
        saveNow()
    }

    /// Forgets the pages last visited at or after `start`, with their searches by meaning and
    /// the site searches learned on their sites. Returns the pages that went.
    func clearHistory(since start: Date) -> [HistoryEntry] {
        _ = loadedHistory()
        let removed = history.removeVisits(since: start)
        guard !removed.isEmpty else { return [] }
        semantic.forgetPagesNoLongerInHistory()
        siteSearches.forgetSites(of: removed.map(\.url))
        guard !isEphemeral else { return removed }
        historySaveTask?.cancel()
        historySaveTask = nil
        saveHistory()
        return removed
    }

    /// Encodes the history here and writes it off the main thread.
    private func saveHistory() {
        if let data = try? historyStore.encode(loadedHistory()) { writer.write(data, to: historyStore.url) }
    }

    private func scheduleHistorySave() {
        historySaveTask?.cancel()
        historySaveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            historySaveTask = nil
            saveHistory()
        }
    }

    // MARK: Tabs

    /// Gives a tab a name of its own; nil or blank gives it back its page's title.
    func rename(_ id: Tab.ID, to name: String?) {
        tabs.update(id) { $0.customTitle = TabMenu.tabName(name) }
        scheduleSave()
    }

    func open(_ url: URL, inNewTab: Bool) {
        if inNewTab || tabs.selectedID == nil {
            let id = tabs.open(Tab(url: url), after: tabs.selectedID)
            // Start loading now, not when the window next lays out the new tab.
            _ = page(for: id)
        } else if let id = tabs.selectedID {
            tabs.update(id) { $0.url = url }
            page(for: id).load(url)
        }
        scheduleSave()
    }

    /// Opens a tab without selecting it and starts loading it, for agents working in the background.
    func openInBackground(_ url: URL, after anchor: Tab.ID?) -> Tab.ID {
        let id = tabs.open(Tab(url: url), after: anchor ?? tabs.tabs.last?.id, selecting: false)
        _ = page(for: id, forAgents: true)
        scheduleSave()
        return id
    }

    func load(_ url: URL, in id: Tab.ID) {
        tabs.update(id) { $0.url = url }
        page(for: id).load(url)
        scheduleSave()
    }

    @discardableResult
    func close(_ id: Tab.ID) -> Bool { closeRemembering(id) != nil }

    /// Closes a tab and returns where it was, for an Undo that outlives the 25 tabs ⇧⌘T keeps.
    func closeRemembering(_ id: Tab.ID) -> ClosedTab? {
        guard let closed = tabs.closeRemembering(id) else { return nil }
        library.unbind(id)
        discardPage(id)
        sessionStorageSnapshots[id] = nil
        recentlyClosed.add(closed)
        scheduleSave()
        return closed
    }

    // MARK: Pinned tabs

    @discardableResult
    func pin(_ id: Tab.ID, at position: Int? = nil) -> Bool {
        guard tabs.pin(id, at: position) else { return false }
        scheduleSave()
        return true
    }

    @discardableResult
    func unpin(_ id: Tab.ID) -> Bool {
        guard tabs.unpin(id) else { return false }
        scheduleSave()
        return true
    }

    /// Closing a pinned tab: it stays in its place, back on the page it was pinned on, and the tab
    /// used before it comes forward. Its page is let go, so it loads fresh, without the Back list,
    /// when you click it, like Arc. False when the tab isn't pinned: close it as usual.
    /// `reloadingIfShown` false: a page closing itself, which must not reload in a loop.
    func leavePinned(_ id: Tab.ID, reloadingIfShown: Bool = true) -> Bool {
        guard tabs.tab(id)?.isPinned == true else { return false }
        if !reloadingIfShown, tabs.visibleIDs.contains(id), tabs.tabs.count == 1 { return true }
        guard let page = tabs.leavePinned(id) else { return false }
        if tabs.visibleIDs.contains(id) {
            // The only tab: nothing else to show, so it just goes back to its page.
            if reloadingIfShown { load(page, in: id) }
            return true
        }
        discardPage(id)
        tabHistories.forget(id)
        sessionStorageSnapshots[id] = nil
        scheduleSave()
        return true
    }

    /// Whether ⌘⇧T has a tab to bring back. Not observed: read it beside `tabs`, which changes with it.
    var canReopenClosedTab: Bool { !recentlyClosed.isEmpty }
    /// Closed tabs, latest first, kept across launches, for ⌘T and `tabs.recentlyClosed`.
    var recentlyClosedTabs: [Tab] { recentlyClosed.latestFirst }

    func reopenClosedTab() {
        guard let closed = recentlyClosed.popLast() else { return }
        tabs.restore(closed)
        scheduleSave()
    }

    /// Puts closed tabs back, last closed first, for Edit › Undo of a close of several tabs.
    /// Tabs already reopened are skipped.
    func restoreClosed(_ closed: [ClosedTab]) {
        for tab in closed.reversed() where tabs.tab(tab.tab.id) == nil {
            recentlyClosed.remove(tab.tab.id)
            tabs.restore(tab)
        }
        scheduleSave()
    }

    /// Reopens one closed tab, for Edit › Undo. Nothing if it was already reopened.
    func reopenClosedTab(_ id: Tab.ID) {
        guard let closed = recentlyClosed.remove(id) else { return }
        tabs.restore(closed)
        scheduleSave()
    }

    // MARK: Archive

    /// The Archive, latest first, for the sidebar and ⌘T.
    var archivedTabs: [Tab] { tabArchive.tabs.map(\.tab) }

    /// Closes a tab into the Archive. Its Back and Forward history is kept for when it comes back.
    @discardableResult
    func archive(_ id: Tab.ID, at date: Date = Date()) -> Bool {
        guard let closed = tabs.closeRemembering(id, at: date) else { return false }
        library.unbind(id)
        discardPage(id)
        sessionStorageSnapshots[id] = nil
        tabArchive.add(closed, at: date)
        scheduleSave()
        return true
    }

    /// Opens an archived tab again where it was. False if it isn't in the Archive.
    @discardableResult
    func restoreArchived(_ id: Tab.ID) -> Bool {
        guard let archived = tabArchive.remove(id) else { return false }
        tabs.restore(archived.closedTab)
        scheduleSave()
        return true
    }

    /// Archives tabs unused for longer than `after`. Favorites' own tabs, tabs playing sound and
    /// `kept` ones stay. A private window never archives: it forgets everything when it closes.
    func archiveIdleTabs(after: ArchiveAfter, protecting kept: Set<Tab.ID> = [], now: Date = Date()) {
        guard !isEphemeral else { return }
        tabArchive.prune(now: now)
        let playing = Set(pageModels.filter { $0.value.state.isPlayingSound }.keys)
        let favorites = Set(library.favorites.compactMap(\.tabID))
        let idle = TabArchive.tabsToArchive(in: tabs, after: after, protected: kept.union(playing).union(favorites), now: now)
        for id in idle { archive(id, at: now) }
    }

    // MARK: Favorites

    func addFavorite(_ id: Tab.ID) {
        guard !isEphemeral, let tab = tabs.tab(id), let url = tab.url else { return }
        // A favorite holds its tab in its tile: the tab leaves the pinned tabs.
        if library.addFavorite(url: url, title: tab.displayTitle, tab: id) { tabs.unpin(id) }
    }

    func removeFavorite(_ id: Favorite.ID) { library.removeFavorite(id) }
    func moveFavorite(_ id: Favorite.ID, to index: Int) { library.moveFavorite(id, to: index) }
    func moveFavorite(_ id: Favorite.ID, before other: Favorite.ID?) { library.moveFavorite(id, before: other) }

    /// Goes to the favorite's own tab, takes over an open tab on that site, or opens one.
    /// The tab belongs to the favorite, so it never shows twice in the sidebar.
    func openFavorite(_ favorite: Favorite) {
        follow(library.opening(favorite.id, in: tabs), for: favorite)
    }

    /// `favorites.resetToSaved`: the favorite's tab goes back to the page you saved.
    func resetFavorite(_ favorite: Favorite) {
        follow(library.resetting(favorite.id, in: tabs), for: favorite)
    }

    private func follow(_ opening: FavoriteOpening?, for favorite: Favorite) {
        switch opening {
        case .select(let id):
            tabs.select(id)
        case .adopt(let id):
            library.bind(favorite.id, to: id)
            tabs.select(id)
        case .open(let url):
            let id = tabs.open(Tab(url: url, title: favorite.title), after: tabs.tabs.last?.id)
            library.bind(favorite.id, to: id)
            _ = page(for: id)
        case .goHome(let id):
            library.bind(favorite.id, to: id)
            tabs.select(id)
            load(favorite.url, in: id)
        case nil:
            return
        }
        scheduleSave()
    }

    /// The tabs the sidebar lists: favorites' own tabs live in their tiles.
    var listedTabs: [Tab] { library.listedTabs(in: tabs) }

    func moveTab(_ id: Tab.ID, before other: Tab.ID?) {
        tabs.move(id, before: other)
        scheduleSave()
    }

    func moveTab(_ id: Tab.ID, to index: Int) {
        tabs.move(id, to: index)
        scheduleSave()
    }

    /// Changes the tabs' folders (`TabFolders.swift`) and saves.
    func editFolders<Result>(_ change: (inout TabList) -> Result) -> Result {
        let result = change(&tabs)
        scheduleSave()
        return result
    }

    // MARK: Hibernation

    /// Puts idle tabs to sleep. A sleeping tab keeps its place, title and address and reloads when you open it.
    func hibernateIdleTabs(after minutes: Int, keepSelected: Bool, protecting kept: Set<Tab.ID> = [], pressure: Hibernation.Pressure = .normal, now: Date = Date()) async {
        guard minutes > 0 else { return }
        // Only the tabs that would sleep are asked whether they play sound: each question is a
        // round trip to a web content process. A busy one is spared and the next in line asked.
        var busy: Set<Tab.ID> = kept
        var asked: Set<Tab.ID> = []
        while true {
            let sleepers = Hibernation.tabsToHibernate(in: tabs, awake: Set(pages.keys), protected: busy, after: minutes, keepSelected: keepSelected, pressure: pressure, now: now)
            let unasked = sleepers.filter { !asked.contains($0) }
            if unasked.isEmpty {
                // Short of memory, tabs sleep without a copy of their page.
                await sleep(sleepers, sparingOnScreen: keepSelected, keepingCopies: pressure == .normal)
                return
            }
            for id in unasked {
                asked.insert(id)
                if let page = pages[id], await page.isBusy() { busy.insert(id) }
            }
        }
    }

    /// Puts tabs to sleep now: idle ones, or the ones `tabs.sleep` and `tabs.sleepOthers` name.
    /// With `sparingOnScreen`, a tab that came on screen meanwhile stays awake. With `keepingCopies`,
    /// each keeps a static copy of its page to show when it's opened again (`SleepingCopies`).
    /// - Returns: how many went to sleep.
    @discardableResult
    func sleep(_ ids: [Tab.ID], sparingOnScreen: Bool = true, keepingCopies: Bool = true) async -> Int {
        var slept = 0
        for id in ids {
            guard let page = pages[id] else { continue }
            // Sign-ins some sites keep in the tab itself come back when it wakes.
            let snapshot = await page.sessionStorageSnapshot()
            // The tab may have closed, or come on screen, while its storage was read.
            guard pages[id] === page, !(sparingOnScreen && tabs.visibleIDs.contains(id)) else { continue }
            if let snapshot { sessionStorageSnapshots[id] = snapshot }
            discardPage(id)
            if keepingCopies { sleepingCopies.take(page, for: id) }
            slept += 1
        }
        return slept
    }

    /// Of `ids`, the awake tabs you'd notice going to sleep: playing media, using the camera or
    /// microphone, or holding text you haven't sent.
    func busyTabs(among ids: [Tab.ID]) async -> Set<Tab.ID> {
        var busy: Set<Tab.ID> = []
        for id in ids {
            if let page = pages[id], await page.isBusy() { busy.insert(id) }
        }
        return busy
    }

    /// The tabs with a live page, not asleep.
    var awakeIDs: Set<Tab.ID> { Set(pages.keys) }

    /// Pages an agent opened run at full speed while hidden; once no agent works, they're
    /// throttled like any other hidden page, until an agent starts again.
    func throttleHiddenPages() {
        for page in pages.values where page.runsWhileHidden { page.runsWhileHidden = false }
    }

    func letPagesRunHidden(_ ids: Set<Tab.ID>) {
        for id in ids { pages[id]?.runsWhileHidden = true }
    }

    var awakeCount: Int { pages.count }
    /// Pages that are loaded, not asleep.
    var awakePages: [PageController] { Array(pages.values) }
    func isAwake(_ id: Tab.ID) -> Bool { pages[id] != nil }

    // MARK: Permissions

    /// The site's decision, counting a "Don't Allow" from a prompt that wasn't remembered.
    func decision(_ permission: SitePermission, for site: String) -> PermissionDecision {
        let saved = permissions.decision(permission, for: site)
        if saved == .ask, unsavedDenials.contains(Self.key(permission, site)) { return .deny }
        return saved
    }

    func setPermission(_ permission: SitePermission, _ decision: PermissionDecision, for site: String) {
        permissions.set(permission, decision, for: site)
        unsavedDenials.remove(Self.key(permission, site))
        quietRequests.settle(with: permissions)
        if decision == .deny {
            for (id, page) in pages where SitePermissionStore.site(of: tabs.tab(id)?.url ?? page.state.url) == site {
                page.stopCapture(permission)
            }
        }
        if permission == .notifications, decision == .allow, !isEphemeral { WebNotificationCenter.shared.requestAuthorization() }
    }

    func resetPermissions(for site: String) {
        permissions.reset(site)
        unsavedDenials = unsavedDenials.filter { !$0.hasSuffix(" " + site) }
    }

    func removeAllPermissions() {
        permissions.removeAll()
        unsavedDenials = []
    }

    /// Answers a page's request: from what's remembered, or by asking the person.
    func decide(_ request: PermissionRequest, in webView: WKWebView) async -> Bool {
        // Private: notifications would outlive the session in Notification Center.
        if isEphemeral, request.permissions.contains(.notifications) { return false }
        var effective = SitePermissionStore()
        for permission in request.permissions {
            effective.set(permission, decision(permission, for: request.site), for: request.site)
        }
        let outcome = request.outcome(in: effective)
        switch outcome {
        case .decided(let allowed):
            return allowed
        case .ask, .quiet:
            // Only the asking tab waits: its question shows while it's on screen (`PermissionPopover`).
            guard let tab = tabID(of: webView) else { return false }
            let pageSite = SitePermissionStore.site(of: webView.url)
            return await quietRequests.wait(for: request, tab: tab, pageSite: pageSite, prompting: outcome == .ask)
        }
    }

    /// Brings up the question for a request waiting behind the address icon; returns its answer.
    func review(_ entry: QuietPermissionQueue.Entry) async -> Bool {
        await quietRequests.wait(for: entry.request, tab: entry.tab, pageSite: entry.pageSite, prompting: true)
    }

    /// Answers the question a tab shows. Nil when it shows none.
    func answerPrompt(in tab: Tab.ID, _ answer: PermissionPrompt.Answer) -> PermissionRequest? {
        guard let entry = quietRequests.prompt(in: tab) else { return nil }
        let allowed = apply(answer, to: entry.request)
        quietRequests.answer(entry.id, allowed: allowed)
        return entry.request
    }

    private func apply(_ answer: PermissionPrompt.Answer, to request: PermissionRequest) -> Bool {
        for permission in request.permissions {
            if answer.remember {
                setPermission(permission, answer.allow ? .allow : .deny, for: request.site)
            } else if !answer.allow {
                unsavedDenials.insert(Self.key(permission, request.site))
            }
        }
        if answer.allow, request.permissions.contains(.notifications) { WebNotificationCenter.shared.requestAuthorization() }
        return answer.allow
    }

    private static func key(_ permission: SitePermission, _ site: String) -> String { "\(permission.rawValue) \(site)" }

    /// The tab showing a web view, if it belongs to this profile.
    func tabID(of webView: WKWebView) -> Tab.ID? {
        pages.first { $0.value.webView === webView }?.key
    }

    /// Takes a blocked pop-up out of the list, to open it: the newest when `url` is nil.
    func takeBlockedPopUp(_ url: URL?, in tab: Tab.ID) -> URL? {
        blockedPopUps.take(url, in: tab)
    }

    /// The live page of a tab, without waking a sleeping one.
    func awakePage(_ id: Tab.ID) -> PageController? { pages[id] }

    private func connectNotifications() {
        notifications.installHandler(in: userContentController)
        notifications.permission = { [weak self] site in
            guard let self, !isEphemeral else { return .deny }
            return decision(.notifications, for: site)
        }
        notifications.request = { [weak self] request, webView in
            guard let self else { return false }
            return await decide(request, in: webView)
        }
        notifications.show = { [weak self] notification, webView in
            guard let self, !isEphemeral, let tab = tabID(of: webView) else { return }
            WebNotificationCenter.shared.post(notification, profile: profileID, tab: tab)
        }
        notifications.close = { site, id in WebNotificationCenter.shared.remove(id, site: site) }
    }

    // MARK: Features

    /// Rebuilds the profile's scripts and rules from the features that are on. Applies from the next page load.
    /// Emptying and filling happen in one step with no suspension, so no page is made in between.
    func install(_ features: [any BrowserFeature]) {
        userContentController.removeAllUserScripts()
        userContentController.removeAllContentRuleLists()
        userContentController.removeAllScriptMessageHandlers()
        // Koru's own bridges (notifications, console) go back first, then each feature's.
        notifications.installHandler(in: userContentController)
        console.installHandler(in: userContentController)
        let own = { (name: String) in !PageScriptSkips.skipsOwn(name) }
        if own("notifications") { userContentController.addUserScript(NotificationBridge.userScript) }
        if own("console") { userContentController.addUserScript(ConsoleBridge.userScript) }
        for feature in features where !PageScriptSkips.skips(feature.id) { feature.install(in: userContentController) }
        if own("agent") { PageController.installAgentTools(in: userContentController) }
        if own("signals") { PageController.installPageSignals(in: userContentController) }
        PageController.installErrorActions(in: userContentController)
        if own("popups") { PageController.installPopUpWatch(in: userContentController) }
        if own("passkeys") { PageController.installPasskeyFallback(in: userContentController) }
    }

    /// Scripts features installed, not counting Koru's own notifications and console scripts or the one agents' page tools use.
    var installedScriptCount: Int {
        let own: Set<String> = [NotificationBridge.userScript.source, ConsoleBridge.userScript.source]
        return userContentController.userScripts.filter {
            !own.contains($0.source) && !PageController.isAgentScript($0) && !PageController.isPageSignalScript($0)
                && !PageController.isPopUpWatchScript($0) && !PageController.isPasskeyFallbackScript($0)
                && !$0.source.contains(SessionStorageSnapshot.restoreMarker)
        }.count
    }

    /// Releases every page. Used before the profile's data is deleted.
    func discardAllPages() {
        for id in Array(pages.keys) { discardPage(id) }
    }

    private func discardPage(_ id: Tab.ID) {
        if let page = pages.removeValue(forKey: id) {
            tabHistories.capture(page.sessionState, for: id)
            changedPages.remove(id)
            page.dismissWaitingDialogs()
            page.stopLoading()
            page.webView.removeFromSuperview()
        }
        pageModels[id] = nil
        sleepingCopies.forget(id)
        clearConsole(id)
        quietRequests.leave(id, to: nil)
        if blockedPopUps.entries.contains(where: { $0.tab == id }) { blockedPopUps.leave(id, to: nil) }
        onPagesChange?()
    }

    // MARK: Persistence

    /// Encodes what changed and hands it to the background writer. `capturingAll` reads every
    /// awake page's history, not just the ones that changed (scrolling alone doesn't report a change):
    /// for quitting, followed by `BackgroundFileWriter.flush()`.
    func saveNow(capturingAll: Bool = false) {
        saveTask?.cancel()
        guard !isEphemeral else { return }
        if let data = try? sessionStore.encode(tabs) { writer.write(data, to: sessionStore.url) }
        for id in capturingAll ? Set(pages.keys) : changedPages {
            if let page = pages[id] { tabHistories.capture(page.sessionState, for: id) }
        }
        changedPages = []
        if recentlyClosedChanged, let data = try? recentlyClosedStore.encode(recentlyClosed) {
            writer.write(data, to: recentlyClosedStore.url)
            recentlyClosedChanged = false
        }
        tabHistories.save(keeping: Set(tabs.tabs.map(\.id)).union(recentlyClosed.ids).union(tabArchive.tabs.map(\.id)))
        if historySaveTask != nil {
            historySaveTask?.cancel()
            historySaveTask = nil
            saveHistory()
        }
    }

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Stops every save of this profile, queued ones too. Used before its folder is deleted.
    func cancelSave() {
        saveTask?.cancel()
        historySaveTask?.cancel()
        historySaveTask = nil
        historyLoad?.cancel()
        writer.discard(under: directory)
    }
}
