import Foundation
import Testing
@testable import BrowserCore

@Suite struct SearchShortcutsTests {
    @Test func aKeywordAndASpaceSearchTheSite() throws {
        let shortcuts = SearchShortcutSettings()
        let (shortcut, query) = try #require(shortcuts.match("yt cats"))
        #expect(shortcut.name == "YouTube")
        #expect(query == "cats")
        #expect(shortcuts.url(for: "  YT   funny cats ")?.absoluteString == "https://www.youtube.com/results?search_query=funny%20cats")
        #expect(shortcuts.url(for: "gh koru")?.absoluteString == "https://github.com/search?q=koru")
    }

    @Test func plainTextIsNotAShortcut() {
        let shortcuts = SearchShortcutSettings()
        #expect(shortcuts.match("yt") == nil)
        #expect(shortcuts.match("yt   ") == nil)
        #expect(shortcuts.match("ytcats") == nil)
        #expect(shortcuts.match("a dog") == nil)
        #expect(shortcuts.match("example.com") == nil)
    }

    @Test func theQueryCantBreakTheAddress() {
        let github = SearchShortcutSettings().shortcut("gh")
        #expect(github?.url(for: "c++ & rust #1")?.absoluteString == "https://github.com/search?q=c%2B%2B%20%26%20rust%20%231")
        #expect(github?.url(for: "café")?.absoluteString == "https://github.com/search?q=caf%C3%A9")
    }

    @Test func everyBuiltInShortcutMakesASecureAddress() {
        #expect(Set(SearchShortcut.builtIn.map(\.keyword)).count == SearchShortcut.builtIn.count)
        for shortcut in SearchShortcut.builtIn {
            #expect(shortcut.url(for: "test")?.scheme == "https", "\(shortcut.keyword)")
            #expect(SearchShortcut.normalizedKeyword(shortcut.keyword) == shortcut.keyword)
        }
    }

    @Test func addingAndChangingYourOwn() throws {
        var shortcuts = SearchShortcutSettings()
        shortcuts.add(try SearchShortcut.make(keyword: " MDB ", name: "Movies", template: "https://movies.example/find?q="))
        #expect(shortcuts.url(for: "mdb alien")?.absoluteString == "https://movies.example/find?q=alien")
        #expect(shortcuts.all.last?.keyword == "mdb")

        // The same keyword changes it; a built-in keyword replaces the built-in in its place.
        shortcuts.add(try SearchShortcut.make(keyword: "mdb", name: "Films", template: "https://films.example/?s=%s"))
        shortcuts.add(try SearchShortcut.make(keyword: "yt", name: "Invidious", template: "https://invidious.example/search?q=%s"))
        #expect(shortcuts.custom.count == 2)
        #expect(shortcuts.shortcut("mdb")?.name == "Films")
        #expect(shortcuts.all.first?.name == "Invidious")
        #expect(shortcuts.all.count == SearchShortcut.builtIn.count + 1)
    }

    @Test func removingABuiltInKeepsItRemoved() throws {
        var shortcuts = SearchShortcutSettings()
        let removed = shortcuts.remove("YT")
        #expect(removed)
        #expect(shortcuts.match("yt cats") == nil)
        let removedTwice = shortcuts.remove("yt")
        let removedUnknown = shortcuts.remove("nope")
        #expect(!removedTwice)
        #expect(!removedUnknown)

        // Adding it back brings it back.
        shortcuts.add(try SearchShortcut.make(keyword: "yt", name: "YouTube", template: "https://www.youtube.com/results?search_query=%s"))
        #expect(shortcuts.removedBuiltIns.isEmpty)
        #expect(shortcuts.match("yt cats") != nil)

        // Removing your version of a built-in removes the keyword altogether.
        let removedOwn = shortcuts.remove("yt")
        #expect(removedOwn)
        #expect(shortcuts.shortcut("yt") == nil)
    }

    @Test func badShortcutsAreRefused() {
        #expect(throws: SearchShortcut.Problem.keyword) { try SearchShortcut.make(keyword: "two words", name: "X", template: "https://x.example/?q=%s") }
        #expect(throws: SearchShortcut.Problem.keyword) { try SearchShortcut.make(keyword: " ", name: "X", template: "https://x.example/?q=%s") }
        #expect(throws: SearchShortcut.Problem.name) { try SearchShortcut.make(keyword: "x", name: " ", template: "https://x.example/?q=%s") }
        #expect(throws: SearchShortcut.Problem.template) { try SearchShortcut.make(keyword: "x", name: "X", template: "javascript:alert(%s)") }
        #expect(throws: SearchShortcut.Problem.template) { try SearchShortcut.make(keyword: "x", name: "X", template: "not an address") }
    }

    @Test func settingsKeepShortcutsAndOldSettingsGetTheBuiltIns() throws {
        var settings = BrowserSettings()
        settings.searchShortcuts.add(try SearchShortcut.make(keyword: "mdb", name: "Movies", template: "https://movies.example/?q=%s"))
        settings.searchShortcuts.remove("gh")
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.searchShortcuts == settings.searchShortcuts)

        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(old.searchShortcuts.all == SearchShortcut.builtIn)
    }

    @Test func theCommandBarPutsTheShortcutFirst() {
        let tab = Tab(url: URL(string: "https://youtube.example/yt-cats"), title: "yt cats compilation")
        let results = CommandBarSearch.suggestions(for: "yt cats", tabs: [tab], shortcuts: SearchShortcutSettings())
        guard case .searchSite(let shortcut, let query)? = results.first else {
            Issue.record("Expected a site search first, got \(results)")
            return
        }
        #expect(shortcut.keyword == "yt")
        #expect(query == "cats")
        // The plain search is still there.
        #expect(results.contains(.search("yt cats")))

        var removed = SearchShortcutSettings()
        removed.remove("yt")
        let plain = CommandBarSearch.suggestions(for: "yt cats", tabs: [tab], shortcuts: removed)
        #expect(!plain.contains { if case .searchSite = $0 { true } else { false } })
    }
}
