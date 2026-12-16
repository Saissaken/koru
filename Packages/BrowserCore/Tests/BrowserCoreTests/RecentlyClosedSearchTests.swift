import Foundation
import Testing
@testable import BrowserCore

@Suite struct RecentlyClosedSearchTests {
    let open = Tab(url: URL(string: "https://github.com/apple/swift"), title: "apple/swift", lastActiveAt: Date(timeIntervalSince1970: 20))
    let recipe = Tab(url: URL(string: "https://cooking.example/paella"), title: "Paella Valenciana")
    let docs = Tab(url: URL(string: "https://developer.apple.com/documentation/swiftui"), title: "SwiftUI Documentation")
    let old1 = Tab(url: URL(string: "https://a.example/"), title: "A")
    let old2 = Tab(url: URL(string: "https://b.example/"), title: "B")

    /// Latest first, as the session keeps them.
    var closed: [Tab] { [recipe, docs, old1, old2] }

    private func reopenID(_ tab: Tab) -> String { "closed:\(tab.id.uuidString)" }

    @Test func emptyBarListsTheLatestClosedAfterOpenTabs() {
        let ids = CommandBarSearch.suggestions(for: "", tabs: [open], closed: closed).map(\.id)
        #expect(ids == ["tab:\(open.id.uuidString)", reopenID(recipe), reopenID(docs), reopenID(old1)])
    }

    @Test func emptyBarFromTheIndexMatches() {
        let index = CommandBarIndex(tabs: [open])
        let ids = CommandBarSearch.suggestions(for: "", in: index, closed: closed).map(\.id)
        #expect(ids == ["tab:\(open.id.uuidString)", reopenID(recipe), reopenID(docs), reopenID(old1)])
    }

    @Test func typingFindsAClosedTabAsAStrongMatch() {
        let results = CommandBarSearch.suggestions(for: "paella", tabs: [open], closed: closed)
        #expect(results.first?.id == reopenID(recipe))
        #expect(results.contains(.search("paella")))
    }

    @Test func aClosedTabDoesNotShowAgainFromHistory() {
        var history = BrowsingHistory()
        history.record(URL(string: "https://cooking.example/paella")!, title: "Paella Valenciana")
        let results = CommandBarSearch.suggestions(for: "paella", tabs: [open], history: history, closed: closed)
        #expect(results.filter { $0.pageURL == recipe.url }.map(\.id) == [reopenID(recipe)])
        let empty = CommandBarSearch.suggestions(for: "", tabs: [open], history: history, closed: closed)
        #expect(empty.filter { $0.pageURL == recipe.url }.count == 1)
    }

    @Test func aClosedPageOpenAgainIsLeftOut() {
        let again = Tab(url: recipe.url, title: "Paella Valenciana")
        let ids = CommandBarSearch.suggestions(for: "", tabs: [again], closed: closed).map(\.id)
        #expect(!ids.contains(reopenID(recipe)))
        let typed = CommandBarSearch.suggestions(for: "paella", tabs: [again], closed: closed).map(\.id)
        #expect(!typed.contains(reopenID(recipe)))
    }

    @Test func aPageClosedTwiceShowsOnce() {
        let again = Tab(url: recipe.url, title: "Paella Valenciana")
        let ids = CommandBarSearch.suggestions(for: "", tabs: [open], closed: [recipe, again, docs]).map(\.id)
        #expect(ids == ["tab:\(open.id.uuidString)", reopenID(recipe), reopenID(docs)])
    }

    @Test func theFullListShowsEveryClosedTabOrTheMatches() {
        #expect(CommandBarSearch.closedTabs(matching: " ", in: closed).map(\.id) == closed.map(reopenID))
        #expect(CommandBarSearch.closedTabs(matching: "swiftui", in: closed).map(\.id) == [reopenID(docs)])
        #expect(CommandBarSearch.closedTabs(matching: "zzzz", in: closed).isEmpty)
    }
}
