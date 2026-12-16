import Foundation
import Testing
@testable import BrowserCore

@Suite struct CommandBarSearchTests {
    let gmail = Tab(url: URL(string: "https://mail.google.com/mail/u/0"), title: "Inbox (3) - Gmail", lastActiveAt: Date(timeIntervalSince1970: 10))
    let github = Tab(url: URL(string: "https://github.com/apple/swift"), title: "apple/swift: The Swift Programming Language", lastActiveAt: Date(timeIntervalSince1970: 20))
    let news = Tab(url: URL(string: "https://www.dailynews.example/world"), title: "Café Society - DAILY NEWS", lastActiveAt: Date(timeIntervalSince1970: 30))

    var tabs: [Tab] { [gmail, github, news] }

    @Test func emptyShowsRecentTabsFirst() {
        let ids = CommandBarSearch.suggestions(for: "", tabs: tabs).map(\.id)
        #expect(ids == [news, github, gmail].map { "tab:\($0.id.uuidString)" })
    }

    @Test func emptyExcludesCurrentTab() {
        let ids = CommandBarSearch.suggestions(for: " ", tabs: tabs, excluding: news.id).map(\.id)
        #expect(!ids.contains("tab:\(news.id.uuidString)"))
        #expect(ids.count == 2)
    }

    @Test func strongTabMatchComesFirst() {
        let results = CommandBarSearch.suggestions(for: "git", tabs: tabs)
        #expect(results.first?.id == "tab:\(github.id.uuidString)")
        #expect(results.contains(.search("git")))
    }

    @Test func weakMatchKeepsSearchFirst() {
        let results = CommandBarSearch.suggestions(for: "swift", tabs: tabs)
        #expect(results.first == .search("swift"))
        #expect(results.contains { $0.id == "tab:\(github.id.uuidString)" })
    }

    @Test func diacriticsAndCaseDoNotMatter() {
        let results = CommandBarSearch.suggestions(for: "CAFE", tabs: tabs)
        #expect(results.contains { $0.id == "tab:\(news.id.uuidString)" })
    }

    @Test func addressComesFirstAsOpen() {
        let results = CommandBarSearch.suggestions(for: "apple.com", tabs: tabs)
        #expect(results.first == .open(URL(string: "https://apple.com")!))
    }

    @Test func noMatchOnlySearch() {
        #expect(CommandBarSearch.suggestions(for: "zzzz", tabs: tabs) == [.search("zzzz")])
    }

    @Test func hostIgnoresWWW() {
        #expect(CommandBarSearch.score(news, query: "dailyn") == 120)
    }
}
