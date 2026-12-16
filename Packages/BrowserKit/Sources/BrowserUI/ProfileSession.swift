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
    public var tabs: TabList
    public private(set) var pageStates: [Tab.ID: PageState] = [:]
    public private(set) var library: ProfileLibrary {
        didSet { if library != oldValue { try? libraryStore.save(library) } }
    }

    @ObservationIgnored private var pages: [Tab.ID: PageController] = [:]
    @ObservationIgnored private var recentlyClosed: [Tab] = []
    @ObservationIgnored let dataStore: WKWebsiteDataStore
    /// Shared by every page of the profile, so features apply to all of them.
    @ObservationIgnored let userContentController = WKUserContentController()
    @ObservationIgnored private let sessionStore: JSONFileStore<TabList>
    /// Back and forward history of each tab, so Back works after a restart or a nap.
    @ObservationIgnored private var histories: TabHistories
    @ObservationIgnored private let historyStore: JSONFileStore<TabHistories>
    @ObservationIgnored private let libraryStore: JSONFileStore<ProfileLibrary>
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// Asked when a page opens another (target=_blank, window.open): whether to show the new tab.
    /// The model keeps agents' popups in the background.
    @ObservationIgnored var selectsOpenedPage: ((_ newTab: Tab.ID, _ opener: Tab.ID) -> Bool)?

    init(profileID: Profile.ID, directory: URL, tabs initial: TabList? = nil, library initialLibrary: ProfileLibrary? = nil) {
        self.profileID = profileID
        sessionStore = JSONFileStore(url: directory.appendingPathComponent("Session.json"))
        historyStore = JSONFileStore(url: directory.appendingPathComponent("TabHistory.json"))
        histories = initial == nil ? historyStore.load() ?? TabHistories() : TabHistories()
        libraryStore = JSONFileStore(url: directory.appendingPathComponent("Library.json"))
        dataStore = WKWebsiteDataStore(forIdentifier: profileID)
        tabs = initial ?? sessionStore.load() ?? TabList()
        library = initialLibrary ?? libraryStore.load() ?? ProfileLibrary()
        if initial != nil { scheduleSave() }
        if let initialLibrary { try? libraryStore.save(initialLibrary) }
    }

    // MARK: Pages

    var selectedPage: PageController? { tabs.selectedID.map(page(for:)) }

    /// The live page for a tab, created (and loaded) on first use.
    func page(for id: Tab.ID) -> PageController {
        if let page = pages[id] { return page }
        let page = PageController(configuration: WebEngine.makeConfiguration(dataStore: dataStore, userContentController: userContentController))
        adopt(page, for: id)
        let url = tabs.tab(id)?.url
        if let history = histories[id] {
            page.restore(history, fallback: url)
        } else if let url {
            page.load(url)
        }
        return page
    }

    private func adopt(_ page: PageController, for id: Tab.ID) {
        pages[id] = page
        page.onStateChange = { [weak self] state in self?.pageDidChange(id, state) }
        page.onOpenNewPage = { [weak self] newPage, inBackground in
            guard let self else { return }
            let tab = Tab()
            adopt(newPage, for: tab.id)
            let selecting = selectsOpenedPage?(tab.id, id) ?? true
            tabs.open(tab, after: id, selecting: !inBackground && selecting)
            scheduleSave()
        }
    }

    private func pageDidChange(_ id: Tab.ID, _ state: PageState) {
        if let icon = state.iconURL, icon != pageStates[id]?.iconURL {
            FaviconStore.shared.update(icon, for: state.url)
        }
        pageStates[id] = state
        tabs.update(id) { tab in
            if let url = state.url { tab.url = url }
            if !state.title.isEmpty { tab.title = state.title }
        }
        scheduleSave()
    }

    // MARK: Tabs

    func open(_ url: URL, inNewTab: Bool) {
        if inNewTab || tabs.selectedID == nil {
            tabs.open(Tab(url: url), after: tabs.selectedID)
        } else if let id = tabs.selectedID {
            tabs.update(id) { $0.url = url }
            page(for: id).load(url)
        }
        scheduleSave()
    }

    /// Opens a tab without selecting it and starts loading it, for agents working in the background.
    func openInBackground(_ url: URL, after anchor: Tab.ID?) -> Tab.ID {
        let id = tabs.open(Tab(url: url), after: anchor ?? tabs.tabs.last?.id, selecting: false)
        _ = page(for: id)
        scheduleSave()
        return id
    }

    func load(_ url: URL, in id: Tab.ID) {
        tabs.update(id) { $0.url = url }
        page(for: id).load(url)
        scheduleSave()
    }

    func close(_ id: Tab.ID) {
        guard let tab = tabs.close(id) else { return }
        discardPage(id)
        recentlyClosed.append(tab)
        if recentlyClosed.count > 25 { recentlyClosed.removeFirst() }
        scheduleSave()
    }

    func reopenClosedTab() {
        guard let tab = recentlyClosed.popLast() else { return }
        tabs.open(tab)
        scheduleSave()
    }

    // MARK: Favorites

    func addFavorite(_ id: Tab.ID) {
        guard let tab = tabs.tab(id), let url = tab.url else { return }
        library.addFavorite(url: url, title: tab.displayTitle)
    }

    func removeFavorite(_ id: Favorite.ID) { library.removeFavorite(id) }
    func moveFavorite(_ id: Favorite.ID, to index: Int) { library.moveFavorite(id, to: index) }

    /// Goes to the favorite's tab if one is open on that site, otherwise opens it.
    func openFavorite(_ favorite: Favorite) {
        let open = tabs.tabs.filter { favorite.matches($0.url) }.max { $0.lastActiveAt < $1.lastActiveAt }
        if let open {
            tabs.select(open.id)
            scheduleSave()
        } else {
            self.open(favorite.url, inNewTab: true)
        }
    }

    // MARK: Hibernation

    /// Puts idle tabs to sleep. A sleeping tab keeps its place, title and address and reloads when you open it.
    func hibernateIdleTabs(after minutes: Int, keepSelected: Bool, protecting kept: Set<Tab.ID> = [], now: Date = Date()) async {
        guard minutes > 0 else { return }
        var busy: Set<Tab.ID> = kept
        for (id, page) in pages {
            if await page.isBusy() { busy.insert(id) }
        }
        let sleepers = Hibernation.tabsToHibernate(in: tabs, awake: Set(pages.keys), protected: busy, after: minutes, keepSelected: keepSelected, now: now)
        for id in sleepers { discardPage(id) }
    }

    var awakeCount: Int { pages.count }
    func isAwake(_ id: Tab.ID) -> Bool { pages[id] != nil }

    // MARK: Features

    /// Rebuilds the profile's scripts and rules from the features that are on. Applies from the next page load.
    func install(_ features: [any BrowserFeature]) async {
        userContentController.removeAllUserScripts()
        userContentController.removeAllContentRuleLists()
        for feature in features { await feature.install(in: userContentController) }
    }

    var installedScriptCount: Int { userContentController.userScripts.count }

    /// Releases every page. Used before the profile's data is deleted.
    func discardAllPages() {
        for id in Array(pages.keys) { discardPage(id) }
    }

    private func discardPage(_ id: Tab.ID) {
        if let page = pages.removeValue(forKey: id) {
            if let history = page.sessionState { histories[id] = history }
            page.stopLoading()
            page.webView.removeFromSuperview()
        }
        pageStates[id] = nil
    }

    // MARK: Persistence

    func saveNow() {
        saveTask?.cancel()
        try? sessionStore.save(tabs)
        for (id, page) in pages {
            if let history = page.sessionState { histories[id] = history }
        }
        histories.keep(only: Set(tabs.tabs.map(\.id)).union(recentlyClosed.map(\.id)))
        try? historyStore.save(histories)
    }

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func cancelSave() { saveTask?.cancel() }
}
