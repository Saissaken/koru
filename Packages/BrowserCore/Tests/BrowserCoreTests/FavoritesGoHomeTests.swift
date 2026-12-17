import Foundation
import Testing
@testable import BrowserCore

@Suite struct FavoritesGoHomeTests {
    private let home = URL(string: "https://mail.example.com/inbox")!

    @Test func wanderedIgnoresSchemeWWWSlashAndFragment() {
        let favorite = Favorite(url: home, title: "Mail")
        #expect(!favorite.hasWandered(URL(string: "http://mail.example.com/inbox/#top")))
        #expect(!favorite.hasWandered(nil))
        #expect(favorite.hasWandered(URL(string: "https://mail.example.com/inbox/42")))
        #expect(favorite.hasWandered(URL(string: "https://mail.example.com/inbox?q=a")))
        #expect(!Favorite(url: URL(string: "https://www.a.com/")!, title: "A").hasWandered(URL(string: "https://a.com")))
    }

    @Test func clickingTheFavoriteYouAreOnTakesItHome() {
        var tabs = TabList()
        let tab = tabs.open(Tab(url: home))
        var library = ProfileLibrary()
        library.addFavorite(url: home, title: "Mail", tab: tab)
        let id = library.favorites[0].id
        // On the saved page, a click just keeps it.
        #expect(library.opening(id, in: tabs) == .select(tab))
        tabs.update(tab) { $0.url = URL(string: "https://mail.example.com/thread/7") }
        #expect(library.opening(id, in: tabs) == .goHome(tab))
    }

    @Test func switchingFromAnotherTabKeepsYourPlace() {
        var tabs = TabList()
        let tab = tabs.open(Tab(url: URL(string: "https://mail.example.com/thread/7")))
        let other = tabs.open(Tab(url: URL(string: "https://swift.org")), selecting: true)
        var library = ProfileLibrary()
        library.addFavorite(url: home, title: "Mail", tab: tab)
        let id = library.favorites[0].id
        #expect(tabs.selectedID == other)
        #expect(library.opening(id, in: tabs) == .select(tab))
        // The command takes it home from anywhere.
        #expect(library.resetting(id, in: tabs) == .goHome(tab))
    }

    @Test func resettingAdoptsOrOpensLikeAClick() {
        var tabs = TabList()
        var library = ProfileLibrary()
        library.addFavorite(url: home, title: "Mail")
        let id = library.favorites[0].id
        #expect(library.resetting(id, in: tabs) == .open(home))
        let same = tabs.open(Tab(url: home))
        #expect(library.resetting(id, in: tabs) == .adopt(same))
        tabs.update(same) { $0.url = URL(string: "https://mail.example.com/settings") }
        #expect(library.resetting(id, in: tabs) == .goHome(same))
        #expect(library.resetting(UUID(), in: tabs) == nil)
    }
}
