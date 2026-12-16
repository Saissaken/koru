import BrowserCore
import Foundation
import Observation
import WebEngine
import WebKit

/// State of the browser for the UI: tabs, settings and the live pages behind them.
/// Pages are created lazily, so restored tabs cost nothing until you open them.
@MainActor
@Observable
public final class BrowserModel {
    public private(set) var tabs: TabList
    public private(set) var pageStates: [Tab.ID: PageState] = [:]
    public var settings: BrowserSettings {
        didSet { if settings != oldValue { saveSettings() } }
    }

    /// The command bar, when it's open.
    public private(set) var commandBar: CommandBarState?

    @ObservationIgnored private var pages: [Tab.ID: PageController] = [:]
    @ObservationIgnored private var recentlyClosed: [Tab] = []
    @ObservationIgnored private let dataStore: WKWebsiteDataStore
    @ObservationIgnored private let sessionStore: JSONFileStore<TabList>
    @ObservationIgnored private let settingsStore: JSONFileStore<BrowserSettings>
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    public init(storageDirectory: URL, dataStore: WKWebsiteDataStore = .default()) {
        sessionStore = JSONFileStore(url: storageDirectory.appendingPathComponent("Session.json"))
        settingsStore = JSONFileStore(url: storageDirectory.appendingPathComponent("Settings.json"))
        self.dataStore = dataStore
        tabs = sessionStore.load() ?? TabList()
        settings = settingsStore.load() ?? BrowserSettings()
    }

    // MARK: Pages

    public var selectedPage: PageController? {
        tabs.selectedID.map(page(for:))
    }

    public func state(of id: Tab.ID) -> PageState? { pageStates[id] }

    /// The live page for a tab, created (and loaded) on first use.
    public func page(for id: Tab.ID) -> PageController {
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

    /// ⌘T: the command bar, whose result opens in a new tab. No blank tab is created until you pick something.
    public func newTab() {
        openCommandBar(.newTab)
    }

    public func select(_ id: Tab.ID) {
        tabs.select(id)
        scheduleSave()
    }

    public func selectAdjacent(_ offset: Int) {
        tabs.selectAdjacent(offset: offset)
    }

    public func select(position: Int) {
        tabs.select(position: position)
    }

    public func close(_ id: Tab.ID) {
        guard let tab = tabs.close(id) else { return }
        if let page = pages.removeValue(forKey: id) {
            page.stopLoading()
            page.webView.removeFromSuperview()
        }
        pageStates[id] = nil
        recentlyClosed.append(tab)
        if recentlyClosed.count > 25 { recentlyClosed.removeFirst() }
        scheduleSave()
    }

    public func closeSelected() {
        if let id = tabs.selectedID { close(id) }
    }

    public func reopenClosedTab() {
        guard let tab = recentlyClosed.popLast() else { return }
        tabs.open(tab)
        scheduleSave()
    }

    public func move(_ id: Tab.ID, to index: Int) {
        tabs.move(id, to: index)
        scheduleSave()
    }

    /// Opens what the user typed in the selected tab, or in a new one if there is none.
    public func go(to text: String) {
        guard let url = AddressInput.url(for: text, searchEngine: settings.searchEngine) else { return }
        open(url, in: .currentTab)
    }

    public func openInNewTab(_ url: URL) {
        open(url, in: .newTab)
    }

    private func open(_ url: URL, in mode: CommandBarState.Mode) {
        if mode == .newTab || tabs.selectedID == nil {
            tabs.open(Tab(url: url), after: tabs.selectedID)
        } else if let id = tabs.selectedID {
            tabs.update(id) { $0.url = url }
            page(for: id).load(url)
        }
        scheduleSave()
    }

    // MARK: Command bar

    public func openCommandBar(_ mode: CommandBarState.Mode) {
        let text = mode == .currentTab ? (tabs.selected?.url?.absoluteString ?? "") : ""
        commandBar = CommandBarState(mode: tabs.isEmpty ? .newTab : mode, initialText: text)
    }

    public func dismissCommandBar() {
        commandBar = nil
    }

    public func suggestions(for text: String) -> [CommandSuggestion] {
        CommandBarSearch.suggestions(for: text, tabs: tabs.tabs, excluding: tabs.selectedID)
    }

    public func perform(_ suggestion: CommandSuggestion) {
        let mode = commandBar?.mode ?? .newTab
        commandBar = nil
        switch suggestion {
        case .switchToTab(let id, _, _):
            select(id)
        case .open(let url):
            open(url, in: mode)
        case .search(let query):
            if let url = settings.searchEngine.url(for: query) { open(url, in: mode) }
        }
    }

    // MARK: Persistence

    public func saveNow() {
        saveTask?.cancel()
        try? sessionStore.save(tabs)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func saveSettings() {
        try? settingsStore.save(settings)
    }
}

public struct CommandBarState: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        /// ⌘T: results open in a new tab.
        case newTab
        /// ⌘L or a click on the address: results replace the current page.
        case currentTab
    }

    public var mode: Mode
    public var initialText: String
}
