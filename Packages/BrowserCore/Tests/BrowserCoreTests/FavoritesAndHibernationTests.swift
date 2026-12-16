import Foundation
import Testing
@testable import BrowserCore

@Suite struct FavoritesTests {
    @Test func matchesSameSiteIgnoringWWWAndPath() {
        let favorite = Favorite(url: URL(string: "https://www.github.com")!, title: "GitHub")
        #expect(favorite.matches(URL(string: "https://github.com/apple/swift")))
        #expect(!favorite.matches(URL(string: "https://gist.github.com")))
        #expect(!favorite.matches(nil))
    }

    @Test func favoriteSitesAnswerLikeIsFavorite() throws {
        var library = ProfileLibrary()
        library.addFavorite(url: try #require(URL(string: "https://www.github.com/")), title: "GitHub")
        let sites = library.favoriteSites
        for text in ["https://github.com/a", "http://www.github.com", "https://gist.github.com/", "https://example.com/"] {
            let url = URL(string: text)
            #expect(sites.contains(url) == library.isFavorite(url), "\(text)")
        }
        #expect(sites.contains(URL(string: "https://github.com/swift")))
        #expect(!sites.contains(nil))
    }

    @Test func addSkipsDuplicatesAndRespectsLimit() {
        var library = ProfileLibrary()
        let first = library.addFavorite(url: URL(string: "https://a.com")!, title: "A")
        let duplicate = library.addFavorite(url: URL(string: "https://www.a.com/x")!, title: "A again")
        #expect(first)
        #expect(!duplicate)
        for i in 0..<20 { library.addFavorite(url: URL(string: "https://site\(i).com")!, title: "\(i)") }
        #expect(library.favorites.count == ProfileLibrary.maxFavorites)
    }

    @Test func rejectsAddressesWithoutHost() {
        var library = ProfileLibrary()
        let added = library.addFavorite(url: URL(string: "about:blank")!, title: "")
        #expect(!added)
    }

    @Test func removeAndMove() {
        var library = ProfileLibrary()
        library.addFavorite(url: URL(string: "https://a.com")!, title: "A")
        library.addFavorite(url: URL(string: "https://b.com")!, title: "B")
        let a = library.favorites[0].id
        library.moveFavorite(a, to: 5)
        #expect(library.favorites.map(\.title) == ["B", "A"])
        library.removeFavorite(a)
        #expect(library.favorites.map(\.title) == ["B"])
    }
}

@Suite struct HibernationTests {
    let now = Date(timeIntervalSince1970: 10_000)

    func list() -> (TabList, [Tab.ID]) {
        var tabs = TabList()
        let old = tabs.open(Tab(), at: now.addingTimeInterval(-3600))
        let recent = tabs.open(Tab(), at: now.addingTimeInterval(-60))
        let oldPlaying = tabs.open(Tab(), at: now.addingTimeInterval(-3600))
        let selectedOld = tabs.open(Tab(), at: now.addingTimeInterval(-3600))
        return (tabs, [old, recent, oldPlaying, selectedOld])
    }

    @Test func sleepsOnlyIdleAwakeUnprotectedUnselectedTabs() {
        let (tabs, ids) = list()
        let result = Hibernation.tabsToHibernate(in: tabs, awake: Set(ids), protected: [ids[2]], after: 15, now: now)
        #expect(result == [ids[0]])
    }

    @Test func alreadySleepingTabsAreSkipped() {
        let (tabs, ids) = list()
        #expect(Hibernation.tabsToHibernate(in: tabs, awake: [ids[1]], after: 15, now: now).isEmpty)
    }

    @Test func backgroundProfilesCanSleepTheirSelectedTab() {
        let (tabs, ids) = list()
        let result = Hibernation.tabsToHibernate(in: tabs, awake: Set(ids), after: 15, keepSelected: false, now: now)
        #expect(result == [ids[0], ids[2], ids[3]])
    }

    @Test func zeroMinutesTurnsItOff() {
        let (tabs, ids) = list()
        #expect(Hibernation.tabsToHibernate(in: tabs, awake: Set(ids), after: 0, now: now).isEmpty)
    }

    @Test func memoryWarningSleepsTabsIdleForAMinute() {
        var tabs = TabList()
        let idle = tabs.open(Tab(), at: now.addingTimeInterval(-120))
        let fresh = tabs.open(Tab(), at: now.addingTimeInterval(-10))
        _ = tabs.open(Tab(), at: now)
        let awake = Set(tabs.tabs.map(\.id))
        #expect(Hibernation.tabsToHibernate(in: tabs, awake: awake, after: 15, now: now).isEmpty)
        #expect(Hibernation.tabsToHibernate(in: tabs, awake: awake, after: 15, pressure: .warning, now: now) == [idle])
        #expect(Hibernation.tabsToHibernate(in: tabs, awake: awake, after: 15, pressure: .critical, now: now) == [idle, fresh])
    }

    @Test func criticalPressureStillSparesProtectedAndOnScreenTabs() {
        let (tabs, ids) = list()
        let result = Hibernation.tabsToHibernate(in: tabs, awake: Set(ids), protected: [ids[2]], after: 15, pressure: .critical, now: now)
        #expect(result == [ids[0], ids[1]])
        #expect(Hibernation.tabsToHibernate(in: tabs, awake: Set(ids), after: 0, pressure: .critical, now: now).isEmpty)
    }

    @Test func tooManyAwakeTabsSleepLeastRecentlyUsedFirst() {
        var tabs = TabList()
        var ids: [Tab.ID] = []
        for minute in 0..<6 { ids.append(tabs.open(Tab(), at: now.addingTimeInterval(-Double(6 - minute) * 60))) }
        // Oldest first: ids[0] used 6 minutes ago, ids[5] (selected) a minute ago.
        let result = Hibernation.tabsToHibernate(in: tabs, awake: Set(ids), protected: [ids[0]], after: 15, maxAwake: 3, now: now)
        #expect(result == [ids[1], ids[2], ids[3]])
    }
}
