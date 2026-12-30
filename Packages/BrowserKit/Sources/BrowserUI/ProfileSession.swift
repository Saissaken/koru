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
    /// Changed only here or through `editTabs`, and saved a moment after every change, so no
    /// caller has to remember to save (AR-09).
    public private(set) var tabs: TabList {
        didSet {
            // Opening a live folder's new item takes its dot away (`LiveFolders.swift`).
            if tabs.selectedID != oldValue.selectedID, let id = tabs.selectedID { tabs.markLiveTabSeen(id) }
            onPagesChange?()
            scheduleSave()
        }
    }
    /// Each awake tab's live page, one observed object a tab, so a page's change redraws only the
    /// views showing that tab (AR-05). The dictionary changes only when a page starts or ends.
    public private(set) var pageModels: [Tab.ID: PageModel] = [:]
    /// `tabs` with each awake page's live title, which can be newer than the tab's own (a title
    /// alone isn't written to `tabs`, AR-05): what's saved, and what agents and ⌘T read.
    var tabsWithLiveTitles: TabList {
        tabs.withTitles(pageModels.compactMapValues { $0.state.title.isEmpty ? nil : $0.state.title })
    }
    /// Sidebar tabs picked with ⌘-click or ⇧-click, to close or move together. Empty most of the time.
    public internal(set) var tabSelection = TabSelection()
    public private(set) var library: ProfileLibrary {
        didSet { if library != oldValue, !isEphemeral { libraryStore.save(library, with: writer) } }
    }

    /// Pages visited in this profile, kept only on this Mac. Briefly empty at launch; whatever must
    /// see all of it calls `loadedHistory()`.
    public var history: BrowsingHistory { visits.entries }
    @ObservationIgnored let visits: ProfileHistory

    @ObservationIgnored var pages: [Tab.ID: PageController] = [:]
    /// Sleeping tabs' `sessionStorage`, in memory only, put back when they wake.
    @ObservationIgnored var sessionStorageSnapshots: [Tab.ID: SessionStorageSnapshot] = [:]
    /// Static copies of sleeping tabs' pages, shown when they're opened again.
    @ObservationIgnored let sleepingCopies: SleepingCopies
    /// Tabs ⇧⌘T can bring back, saved with the session so they outlive a relaunch.
    @ObservationIgnored var recentlyClosed = RecentlyClosedTabs() {
        didSet { recentlyClosedChanged = true }
    }
    @ObservationIgnored var recentlyClosedChanged = false
    @ObservationIgnored let recentlyClosedStore: JSONFileStore<RecentlyClosedTabs>
    /// Tabs that closed themselves after going unused, shown at the bottom of the sidebar.
    public private(set) var tabArchive: TabArchive {
        didSet { if tabArchive != oldValue, !isEphemeral { archiveStore.save(tabArchive, with: writer) } }
    }
    @ObservationIgnored private let archiveStore: JSONFileStore<TabArchive>
    @ObservationIgnored let dataStore: WKWebsiteDataStore
    /// Sign-ins of their own inside this profile; a tab names one with `containerID`.
    public internal(set) var containers: ContainerList {
        didSet { if containers != oldValue, !isEphemeral { containersStore.save(containers, with: writer) } }
    }
    @ObservationIgnored private let containersStore: JSONFileStore<ContainerList>
    /// Searches ⌘T learned from sites' own search boxes. None in a private window; cleared with the history.
    public private(set) var siteSearches: SiteSearches {
        didSet { if siteSearches != oldValue, !isEphemeral { siteSearchesStore.save(siteSearches, with: writer) } }
    }
    @ObservationIgnored private let siteSearchesStore: JSONFileStore<SiteSearches>
    /// Each container's WebKit store, made on first use. A private window's live only in memory.
    @ObservationIgnored var containerStores: [TabContainer.ID: WKWebsiteDataStore] = [:]
    /// The profile's proxy and its password, on its store and every container's (`useProxy`).
    @ObservationIgnored var proxy: (setting: ProfileProxy, password: String?)?
    /// Shared by every page of the profile, so features apply to all of them.
    @ObservationIgnored let userContentController = WKUserContentController()
    @ObservationIgnored let directory: URL
    @ObservationIgnored let sessionStore: JSONFileStore<TabList>
    /// Back and forward history of each tab, so Back works after a restart or a nap.
    /// One file a tab, read when its page is created and written only when it changed.
    @ObservationIgnored var tabHistories: TabHistoryJournal
    /// Awake pages whose state changed since the last save, so only their history is read again.
    @ObservationIgnored var changedPages: Set<Tab.ID> = []
    /// Every file of the profile is written off the main thread, and on quit by `BrowserModel.saveNow()`.
    @ObservationIgnored let writer = BackgroundFileWriter.shared
    @ObservationIgnored private let libraryStore: JSONFileStore<ProfileLibrary>
    @ObservationIgnored var saveTask: Task<Void, Never>?
    /// What each site of this profile may use. Profiles keep their own, like their sign-ins.
    public internal(set) var permissions: SitePermissionStore {
        didSet { if permissions != oldValue, !isEphemeral { permissionsStore.save(permissions, with: writer) } }
    }
    @ObservationIgnored private let permissionsStore: JSONFileStore<SitePermissionStore>
    /// How big each site of this profile shows. A private window remembers it until it closes.
    public internal(set) var zooms: SiteZoomStore {
        didSet { if zooms != oldValue, !isEphemeral { zoomStore.save(zooms, with: writer) } }
    }
    @ObservationIgnored private let zoomStore: JSONFileStore<SiteZoomStore>
    /// Tabs you muted, while the app runs, so a tab that sleeps and wakes up stays quiet.
    @ObservationIgnored var mutedTabs: Set<Tab.ID> = []
    /// Choices made in a prompt without "Remember", kept until the app quits so a page can't ask again and again.
    @ObservationIgnored var unsavedDenials: Set<String> = []
    /// Location and notification requests made without a click, waiting behind the address icon.
    @ObservationIgnored let quietRequests = QuietPermissionRequests()
    /// Pop-ups pages tried to open without a click, for the icon by the address. In memory only.
    var blockedPopUps = BlockedPopUpList()
    /// Gives pages `Notification`; see WebNotifications.swift.
    @ObservationIgnored let notifications = NotificationBridge()
    /// Copies pages' console lines into `consoleLogs`, for `page.console`.
    @ObservationIgnored let console = ConsoleBridge()
    /// Each tab's latest console lines, in memory only.
    @ObservationIgnored private(set) var consoleLogs: [Tab.ID: ConsoleLog] = [:]
    /// Console errors since each tab's page last started loading, for developer mode's count by
    /// the address: a reload after a fix starts again at 0. Observed, unlike the log.
    private(set) var consoleErrorCounts: [Tab.ID: Int] = [:]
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
        visits = ProfileHistory(directory: directory, isEphemeral: isEphemeral, writer: .shared)
        semantic = SemanticIndexer(directory: directory, isPrivate: isEphemeral)
        permissionsStore = JSONFileStore(url: directory.appendingPathComponent("Permissions.json"))
        zoomStore = JSONFileStore(url: directory.appendingPathComponent("Zoom.json"))
        archiveStore = JSONFileStore(url: directory.appendingPathComponent("Archive.json"), prettyPrinted: false)
        containersStore = Self.containersStore(in: directory)
        siteSearchesStore = JSONFileStore(url: directory.appendingPathComponent("SiteSearches.json"))
        recentlyClosedStore = JSONFileStore(url: directory.appendingPathComponent("RecentlyClosed.json"), prettyPrinted: false)
        if isEphemeral {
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
        visits.startLoading()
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
        let configuration = FlowTrace.newTab.measure("configuration") { WebEngine.makeConfiguration(dataStore: dataStore, userContentController: userContentController, forAgents: forAgents) }
        FlowTrace.newTab.measure("features configure") { configurePage?(configuration) }
        // After the features: extensions start with the profile's own store, then a container's
        // tab swaps in its store, so its sign-ins stay apart.
        if let container = tabs.tab(id)?.containerID { configuration.websiteDataStore = dataStore(forContainer: container) }
        let page = FlowTrace.newTab.measure("web view") { PageController(configuration: configuration) }
        adopt(page, for: id)
        sleepingCopies.wake(id, onScreen: tabs.visibleInEveryWindow.contains(id))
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
            FlowTrace.newTab.measure("page state") { pageDidChange(id, state) }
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
        // session only when the address changed or a load ended, so a tick doesn't redraw every
        // sidebar row or save the session again (see docs/audits/PERFORMANCE_AUDIT.md, P2).
        // A title alone (a chat's unread count) isn't written: the row reads it from `PageModel`,
        // so only that row redraws, and the save takes it from there (`tabsWithLiveTitles`, AR-05).
        if let tab = tabs.tab(id) {
            let url = state.url ?? tab.url
            let title = state.title.isEmpty ? tab.title : state.title
            let commits = url != tab.url || previous == nil || (previous?.isLoading == true && !state.isLoading)
            if commits, url != tab.url || title != tab.title {
                tabs.update(id) { tab in
                    tab.url = url
                    tab.title = title
                }
            } else if title != tab.title, previous?.title != state.title {
                scheduleSave()
            }
        }
        let navigated = previous?.url != state.url || previous?.title != state.title || previous?.isLoading != state.isLoading
        if navigated { onPagesChange?() }
        if navigated, !isEphemeral, let url = state.url, !state.isLoading || !state.title.isEmpty {
            visits.record(url, title: state.title, at: Date())
        }
    }

    /// Forgets a site search ⌘T learned (`searchShortcuts.remove`). False when it has none with this keyword.
    func forgetSiteSearch(_ keyword: String) -> Bool {
        siteSearches.forget(keyword)
    }

    // MARK: Containers

    /// Opens a tab in a container, below the current one, and starts loading it.
    func open(_ url: URL, inContainer container: TabContainer.ID) -> Tab.ID {
        let id = tabs.open(Tab(url: url, containerID: container), after: tabs.selectedID)
        _ = page(for: id)
        return id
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

    // MARK: History

    /// The whole history, read from disk here if the background read hasn't finished yet.
    func loadedHistory() -> BrowsingHistory { visits.loaded() }

    func clearHistory() {
        // What's on disk goes too: the background read, if still running, is dropped.
        visits.clear()
        semantic.clear()
        siteSearches.clear()
        // Closed tabs are pages you visited: they go with the history, from disk too.
        recentlyClosed.removeAll()
        guard !isEphemeral else { return }
        saveNow()
    }

    /// Forgets the pages last visited at or after `start`, with their searches by meaning and
    /// the site searches learned on their sites. Returns the pages that went.
    func clearHistory(since start: Date) -> [HistoryEntry] {
        let removed = visits.removeVisits(since: start)
        guard !removed.isEmpty else { return [] }
        semantic.forgetPagesNoLongerInHistory()
        siteSearches.forgetSites(of: removed.map(\.url))
        return removed
    }

    // MARK: Tabs

    /// Gives a tab a name of its own; nil or blank gives it back its page's title.
    func rename(_ id: Tab.ID, to name: String?) {
        tabs.update(id) { $0.customTitle = TabMenu.tabName(name) }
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
    }

    /// Opens a tab without selecting it and starts loading it, for agents working in the background.
    /// An agent's tab stays unselected even when the window shows no tab (`byAgent`).
    func openInBackground(_ url: URL, after anchor: Tab.ID?, byAgent: Bool = false) -> Tab.ID {
        let tab = Tab(url: url), place = anchor ?? tabs.tabs.last?.id
        let id = byAgent ? tabs.openForAgent(tab, after: place) : tabs.open(tab, after: place, selecting: false)
        _ = page(for: id, forAgents: true)
        return id
    }

    func load(_ url: URL, in id: Tab.ID) {
        tabs.update(id) { $0.url = url }
        page(for: id).load(url)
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
    func pin(_ id: Tab.ID, at position: Int? = nil, folder: String? = nil) -> Bool {
        tabs.pin(id, at: position, folder: folder)
    }

    @discardableResult
    func unpin(_ id: Tab.ID) -> Bool {
        tabs.unpin(id)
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

    /// Moves a tab or a favorite to an exact place in the sidebar (`tabs.place`).
    @discardableResult
    func place(_ id: UUID, at place: SidebarPlace) -> Bool {
        var content = SidebarContent(tabs: tabs, library: library)
        guard content.place(id, at: place) else { return false }
        // The favorites first: a tab that joins them never shows twice.
        if library != content.library { library = content.library }
        if tabs != content.tabs { tabs = content.tabs }
        return true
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
    }

    /// The tabs the sidebar lists: favorites' own tabs live in their tiles.
    var listedTabs: [Tab] { library.listedTabs(in: tabs) }

    func moveTab(_ id: Tab.ID, before other: Tab.ID?) { tabs.move(id, before: other) }
    func moveTab(_ id: Tab.ID, to index: Int) { tabs.move(id, to: index) }

    /// Changes the tabs (split view, folders in `TabFolders.swift`, notes…); saved like every change.
    @discardableResult
    func editTabs<Result>(_ change: (inout TabList) -> Result) -> Result { change(&tabs) }

    /// Releases every page. Used before the profile's data is deleted.
    func discardAllPages() {
        for id in Array(pages.keys) { discardPage(id) }
    }

    func discardPage(_ id: Tab.ID) {
        // The page's live title stays with the tab once the page is gone.
        if let title = pageModels[id]?.state.title, !title.isEmpty, let tab = tabs.tab(id), tab.title != title {
            tabs.update(id) { $0.title = title }
        }
        if let page = pages.removeValue(forKey: id) {
            FlowTrace.hibernation.measure("history capture") { tabHistories.capture(page.sessionState, for: id) }
            changedPages.remove(id)
            FlowTrace.hibernation.measure("page teardown") {
                page.dismissWaitingDialogs()
                page.stopLoading()
                page.webView.removeFromSuperview()
            }
        }
        FlowTrace.hibernation.measure("tab state") {
            pageModels[id] = nil
            sleepingCopies.forget(id)
            clearConsole(id)
            quietRequests.leave(id, to: nil)
            if blockedPopUps.entries.contains(where: { $0.tab == id }) { blockedPopUps.leave(id, to: nil) }
        }
        onPagesChange?()
    }
}

extension ProfileSession {
    /// Pins again what Arc had pinned, with the tabs that come back from the Archive or the recently
    /// closed ones (`ArcPinRepair`).
    func apply(_ change: ArcPinRepair.Change) {
        for id in change.reopened {
            recentlyClosed.remove(id)
            tabArchive.remove(id)
        }
        tabs = change.tabs
    }
}
