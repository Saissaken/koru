import BrowserCore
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

    @ObservationIgnored private var pages: [Tab.ID: PageController] = [:]
    @ObservationIgnored private var recentlyClosed: [Tab] = []
    @ObservationIgnored let dataStore: WKWebsiteDataStore
    @ObservationIgnored private let sessionStore: JSONFileStore<TabList>
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(profileID: Profile.ID, directory: URL, tabs initial: TabList? = nil) {
        self.profileID = profileID
        sessionStore = JSONFileStore(url: directory.appendingPathComponent("Session.json"))
        dataStore = WKWebsiteDataStore(forIdentifier: profileID)
        tabs = initial ?? sessionStore.load() ?? TabList()
        if initial != nil { scheduleSave() }
    }

    // MARK: Pages

    var selectedPage: PageController? { tabs.selectedID.map(page(for:)) }

    /// The live page for a tab, created (and loaded) on first use.
    func page(for id: Tab.ID) -> PageController {
        if let page = pages[id] { return page }
        let page = PageController(configuration: WebEngine.makeConfiguration(dataStore: dataStore))
        adopt(page, for: id)
        if let url = tabs.tab(id)?.url { page.load(url) }
        return page
    }

    private func adopt(_ page: PageController, for id: Tab.ID) {
        pages[id] = page
        page.onStateChange = { [weak self] state in self?.pageDidChange(id, state) }
        page.onOpenNewPage = { [weak self] newPage, inBackground in
            guard let self else { return }
            let tab = Tab()
            adopt(newPage, for: tab.id)
            tabs.open(tab, after: id, selecting: !inBackground)
            scheduleSave()
        }
    }

    private func pageDidChange(_ id: Tab.ID, _ state: PageState) {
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

    /// Releases every page. Used before the profile's data is deleted.
    func discardAllPages() {
        for id in Array(pages.keys) { discardPage(id) }
    }

    private func discardPage(_ id: Tab.ID) {
        if let page = pages.removeValue(forKey: id) {
            page.stopLoading()
            page.webView.removeFromSuperview()
        }
        pageStates[id] = nil
    }

    // MARK: Persistence

    func saveNow() {
        saveTask?.cancel()
        try? sessionStore.save(tabs)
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
