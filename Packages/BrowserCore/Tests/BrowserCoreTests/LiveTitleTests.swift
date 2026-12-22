import Foundation
import Testing
@testable import BrowserCore

/// A page's title change alone isn't written to the tab list: the row and the save read it live (AR-05).
@Suite struct LiveTitleTests {
    @Test func displayTitlePrefersTheLiveTitle() {
        let tab = Tab(url: URL(string: "https://chat.example.com/"), title: "Chat")
        #expect(tab.displayTitle(live: "(3) Chat") == "(3) Chat")
        #expect(tab.displayTitle(live: "") == "Chat")
        #expect(tab.displayTitle(live: nil) == "Chat")
        // A name the person gave wins over the page's title, live or not.
        let renamed = Tab(url: tab.url, title: "Chat", customTitle: "Team")
        #expect(renamed.displayTitle(live: "(3) Chat") == "Team")
        // No title at all: the host, as before.
        #expect(Tab(url: tab.url).displayTitle(live: "  ") == "chat.example.com")
    }

    @Test func withTitlesReplacesOnlyGivenTitles() {
        var list = TabList()
        let a = list.open(Tab(url: URL(string: "https://a.example/"), title: "A"))
        let b = list.open(Tab(url: URL(string: "https://b.example/"), title: "B"))
        let live = list.withTitles([a: "A (2)", b: "", UUID(): "Gone"])
        #expect(live.tab(a)?.title == "A (2)")
        #expect(live.tab(b)?.title == "B")
        #expect(live.tabs.count == 2)
        // The list itself is unchanged.
        #expect(list.tab(a)?.title == "A")
    }
}
