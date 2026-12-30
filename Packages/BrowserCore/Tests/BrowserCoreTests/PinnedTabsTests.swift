import Foundation
import Testing
@testable import BrowserCore

@Suite struct PinnedTabsTests {
    private func tab(_ host: String, folder: String? = nil) -> Tab {
        Tab(url: URL(string: "https://\(host)/"), title: host, folder: folder)
    }

    /// Four tabs, a to d; d selected.
    private func list() -> (TabList, [Tab]) {
        let tabs = ["a.example", "b.example", "c.example", "d.example"].map { tab($0) }
        var list = TabList()
        for tab in tabs { list.open(tab) }
        return (list, tabs)
    }

    @Test func pinningKeepsThePageAndPutsTheTabLastAmongThePinned() {
        var (list, tabs) = list()
        let pinnedC = list.pin(tabs[2].id)
        #expect(pinnedC)
        let pinnedD = list.pin(tabs[3].id)
        #expect(pinnedD)
        #expect(list.pinnedTabs.map(\.id) == [tabs[2].id, tabs[3].id])
        #expect(list.tabs.map(\.id) == [tabs[2].id, tabs[3].id, tabs[0].id, tabs[1].id])
        #expect(list.tab(tabs[2].id)?.pinnedURL == URL(string: "https://c.example/"))
    }

    @Test func aPinnedTabOffersCloseOnlyWhileOpen() {
        let page = URL(string: "https://a.example/")
        let pinned = Tab(url: page, pinnedURL: page)
        #expect(pinned.offersClose(isOpen: true))
        #expect(!pinned.offersClose(isOpen: false))
        // An everyday tab can be closed asleep too.
        #expect(Tab(url: page).offersClose(isOpen: false))
    }

    @Test func pinningAtAPositionMovesAPinnedTabAndKeepsItsPage() {
        var (list, tabs) = list()
        list.pin(tabs[0].id)
        list.pin(tabs[1].id)
        list.update(tabs[1].id) { $0.url = URL(string: "https://b.example/elsewhere") }
        list.pin(tabs[1].id, at: 0)
        #expect(list.pinnedTabs.map(\.id) == [tabs[1].id, tabs[0].id])
        #expect(list.tab(tabs[1].id)?.pinnedURL == URL(string: "https://b.example/"))
        list.pin(tabs[1].id, at: 99)
        #expect(list.pinnedTabs.map(\.id) == [tabs[0].id, tabs[1].id])
    }

    @Test func aPinnedTabLeavesItsFolder() {
        var list = TabList()
        let filed = tab("a.example", folder: "Work")
        list.open(filed)
        list.pin(filed.id)
        #expect(list.tab(filed.id)?.folder == nil)
    }

    @Test func aBlankTabCannotBePinned() {
        var list = TabList()
        let blank = Tab()
        list.open(blank)
        let pinnedBlank = list.pin(blank.id)
        #expect(!pinnedBlank)
        let pinnedMissing = list.pin(UUID())
        #expect(!pinnedMissing)
        #expect(list.pinnedTabs.isEmpty)
    }

    @Test func unpinningPutsTheTabFirstBelowTheLine() {
        var (list, tabs) = list()
        list.pin(tabs[2].id)
        list.pin(tabs[3].id)
        let unpinned = list.unpin(tabs[3].id)
        #expect(unpinned)
        #expect(list.tab(tabs[3].id)?.isPinned == false)
        #expect(list.tabs.map(\.id) == [tabs[2].id, tabs[3].id, tabs[0].id, tabs[1].id])
        let unpinnedTwice = list.unpin(tabs[0].id)
        #expect(!unpinnedTwice)
    }

    @Test func closingAPinnedTabSelectsTheTabUsedBeforeAndGoesBackToItsPage() {
        var (list, tabs) = list()
        list.pin(tabs[3].id)
        list.select(tabs[1].id)
        list.select(tabs[3].id)
        list.update(tabs[3].id) { $0.url = URL(string: "https://d.example/somewhere/else") }
        #expect(list.tab(tabs[3].id)?.hasLeftPinnedPage == true)
        let page = list.leavePinned(tabs[3].id)
        #expect(page == URL(string: "https://d.example/"))
        #expect(list.selectedID == tabs[1].id)
        #expect(list.tab(tabs[3].id)?.url == URL(string: "https://d.example/"))
        #expect(list.tab(tabs[3].id)?.displayTitle == "d.example")
        #expect(list.tab(tabs[3].id)?.hasLeftPinnedPage == false)
        #expect(list.tabs.count == 4)
        let notPinned = list.leavePinned(tabs[0].id)
        #expect(notPinned == nil)
    }

    @Test func closingAPinnedTabInASplitEndsTheSplit() {
        var (list, tabs) = list()
        list.pin(tabs[3].id)
        list.openSplit(with: tabs[0].id)
        #expect(list.split != nil)
        _ = list.leavePinned(tabs[3].id)
        #expect(list.split == nil)
    }

    @Test func theSavedPageIgnoresSchemeWwwSlashAndFragment() {
        var pinned = Tab(url: URL(string: "http://www.d.example/#top"), pinnedURL: URL(string: "https://d.example"))
        #expect(!pinned.hasLeftPinnedPage)
        pinned.url = URL(string: "https://d.example/inbox")
        #expect(pinned.hasLeftPinnedPage)
        #expect(!Tab(url: URL(string: "https://d.example/inbox")).hasLeftPinnedPage)
    }

    @Test func pinnedTabsAreNeverArchived() {
        var (list, tabs) = list()
        let now = Date()
        for tab in tabs { list.update(tab.id) { $0.lastActiveAt = now.addingTimeInterval(-3 * 24 * 3600) } }
        list.pin(tabs[0].id)
        let archived = TabArchive.tabsToArchive(in: list, after: .day, now: now)
        #expect(!archived.contains(tabs[0].id))
        #expect(archived.contains(tabs[1].id))
    }

    @Test func aFavoriteNeverTakesOverAPinnedTab() {
        var (list, tabs) = list()
        list.pin(tabs[0].id)
        let library = ProfileLibrary(favorites: [Favorite(url: URL(string: "https://a.example/")!, title: "A")])
        #expect(library.opening(library.favorites[0].id, in: list) == .open(URL(string: "https://a.example/")!))
    }

    @Test func cleanUpClosesEveryTabBelowTheLineButKeptOnes() {
        var (list, tabs) = list()
        list.pin(tabs[0].id)
        list.update(tabs[2].id) { $0.folder = "Work" }
        #expect(TabList.cleanUpIDs(in: list.tabs) == [tabs[1].id, tabs[2].id, tabs[3].id])
        #expect(TabList.cleanUpIDs(in: list.tabs, keeping: [tabs[3].id]) == [tabs[1].id, tabs[2].id])
        #expect(TabList.cleanUpIDs(in: list.pinnedTabs).isEmpty)
    }

    @Test func aPinStaysAcrossASave() throws {
        var (list, tabs) = list()
        list.pin(tabs[1].id)
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(list))
        #expect(decoded.pinnedTabs.map(\.id) == [tabs[1].id])
        // Tabs saved before pinning existed load unpinned.
        let old = try JSONDecoder().decode(Tab.self, from: Data(#"{"id":"\#(UUID().uuidString)","title":"","lastActiveAt":0}"#.utf8))
        #expect(!old.isPinned)
    }
}
