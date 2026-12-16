import Foundation
import Testing
@testable import BrowserCore

@Suite struct ReorderTests {
    @Test func moveTabBeforeAnotherOrToTheEnd() {
        var list = TabList()
        let a = list.open(Tab())
        let b = list.open(Tab())
        let c = list.open(Tab())
        list.move(c, before: a)
        #expect(list.tabs.map(\.id) == [c, a, b])
        list.move(c, before: nil)
        #expect(list.tabs.map(\.id) == [a, b, c])
        list.move(a, before: a)
        #expect(list.tabs.map(\.id) == [a, b, c])
        list.move(a, before: UUID())
        #expect(list.tabs.map(\.id) == [b, c, a])
    }

    @Test func rowsALazyListNeverLaidOutGetPlacesFromTheirNeighbors() throws {
        let row = { (y: CGFloat) in CGRect(x: 0, y: y, width: 200, height: 30) }
        let filled = try #require(ReorderSlots.fill([nil, row(32), row(64), nil, nil]))
        #expect(filled.map(\.minY) == [0, 32, 64, 96, 128])
        #expect(filled.allSatisfy { $0.height == 30 && $0.width == 200 })
        // All measured: unchanged, even with a folder header making one gap larger.
        let all = [row(0), row(32), row(90)]
        #expect(ReorderSlots.fill(all) == all)
        #expect(ReorderSlots.fill([nil, nil]) == nil)
        // One measured row and no neighbor: its own height is the step.
        #expect(ReorderSlots.fill([row(10), nil])?.last?.minY == 40)
    }

    @Test func moveFavoriteBeforeAnother() {
        var library = ProfileLibrary()
        for name in ["a", "b", "c"] { library.addFavorite(url: URL(string: "https://\(name).com")!, title: name) }
        let ids = library.favorites.map(\.id)
        library.moveFavorite(ids[2], before: ids[0])
        #expect(library.favorites.map(\.title) == ["c", "a", "b"])
        library.moveFavorite(ids[2], before: nil)
        #expect(library.favorites.map(\.title) == ["a", "b", "c"])
    }

    @Test func moveProfileClampsAndKeepsActive() {
        var list = ProfileList()
        let personal = list.activeID
        let work = list.add(Profile(name: "Work"))
        list.move(work, to: -5)
        #expect(list.profiles.map(\.id) == [work, personal])
        #expect(list.activeID == work)
        list.move(work, to: 99)
        #expect(list.profiles.map(\.id) == [personal, work])
    }
}

@Suite struct FavoriteTabTests {
    let site = URL(string: "https://github.com/apple")!

    @Test func addingFromATabOwnsItAndHidesItFromTheList() {
        var tabs = TabList()
        let other = tabs.open(Tab(url: URL(string: "https://example.com")))
        let tab = tabs.open(Tab(url: site, title: "GitHub"))
        var library = ProfileLibrary()
        library.addFavorite(url: site, title: "GitHub", tab: tab)
        #expect(library.favorite(owning: tab)?.title == "GitHub")
        #expect(library.listedTabs(in: tabs).map(\.id) == [other])
        #expect(library.opening(library.favorites[0].id, in: tabs) == .select(tab))
    }

    @Test func openingNeverDuplicates() {
        var tabs = TabList()
        let old = tabs.open(Tab(url: URL(string: "https://www.github.com/x"), lastActiveAt: Date(timeIntervalSince1970: 1)), at: Date(timeIntervalSince1970: 1))
        let recent = tabs.open(Tab(url: site), at: Date(timeIntervalSince1970: 5))
        var library = ProfileLibrary()
        library.addFavorite(url: site, title: "GitHub")
        let id = library.favorites[0].id
        // An open tab on the same site is taken over, the one used last.
        #expect(library.opening(id, in: tabs) == .adopt(recent))
        library.bind(id, to: recent)
        #expect(library.opening(id, in: tabs) == .select(recent))
        #expect(library.listedTabs(in: tabs).map(\.id) == [old])
    }

    @Test func opensWhenNothingIsOpenAndForgetsClosedTabs() {
        var tabs = TabList()
        let tab = tabs.open(Tab(url: site))
        var library = ProfileLibrary()
        library.addFavorite(url: site, title: "GitHub", tab: tab)
        tabs.close(tab)
        library.dropMissingTabs(in: tabs)
        #expect(library.favorites[0].tabID == nil)
        #expect(library.opening(library.favorites[0].id, in: tabs) == .open(site))
    }

    @Test func aTabBelongsToOneFavoriteAtMost() {
        var tabs = TabList()
        let tab = tabs.open(Tab(url: site))
        var library = ProfileLibrary()
        library.addFavorite(url: site, title: "GitHub", tab: tab)
        library.addFavorite(url: URL(string: "https://swift.org")!, title: "Swift")
        library.bind(library.favorites[1].id, to: tab)
        #expect(library.favorites.map(\.tabID) == [nil, tab])
        library.unbind(tab)
        #expect(library.favorites.allSatisfy { $0.tabID == nil })
    }

    @Test func tileShowsAsCurrent() {
        var tabs = TabList()
        let owned = tabs.open(Tab(url: site))
        let loose = tabs.open(Tab(url: URL(string: "https://github.com/other")))
        var library = ProfileLibrary()
        library.addFavorite(url: site, title: "GitHub", tab: owned)
        // Navigating away inside the favorite's tab keeps the tile lit; another GitHub tab doesn't light it.
        tabs.update(owned) { $0.url = URL(string: "https://swift.org") }
        #expect(library.isShowing(library.favorites[0], selected: tabs.tab(owned)))
        #expect(!library.isShowing(library.favorites[0], selected: tabs.tab(loose)))
    }

    @Test func oldFavoritesWithoutATabStillDecode() throws {
        let json = #"{"favorites":[{"id":"\#(UUID().uuidString)","url":"https:\/\/a.com","title":"A"}]}"#
        let library = try JSONDecoder().decode(ProfileLibrary.self, from: Data(json.utf8))
        #expect(library.favorites.count == 1 && library.favorites[0].tabID == nil)
    }

    @Test func backupKeepsEachFavoriteWithItsTab() throws {
        var tabs = TabList()
        _ = tabs.open(Tab(url: URL(string: "https://example.com")))
        let tab = tabs.open(Tab(url: site))
        var library = ProfileLibrary()
        library.addFavorite(url: site, title: "GitHub", tab: tab)
        let backup = ProfileBackup(profile: Profile(name: "Work"), tabs: tabs, library: library)
        let (_, newTabs, newLibrary) = try ProfileBackup.decode(backup.encoded()).importable(existingNames: [])
        #expect(newLibrary.favorites[0].tabID == newTabs.tabs[1].id)
        #expect(newTabs.tabs[1].id != tab)
    }
}
