import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteSearchesTests {
    private static func form(_ page: String, _ action: String, _ fields: [(String, String)], search: String) -> SearchFormSubmission {
        SearchFormSubmission(page: URL(string: page)!, action: URL(string: action)!,
                             fields: fields.map { (name: $0.0, value: $0.1) }, searchField: search)
    }

    private static let amazon = form("https://www.amazon.com/", "https://www.amazon.com/s",
                                     [("i", "aps"), ("k", "desk lamp")], search: "k")

    @Test func learnsTheSiteSearch() throws {
        var searches = SiteSearches()
        let learned = searches.learn(Self.amazon)
        #expect(learned)
        let shortcut = try #require(searches.shortcuts.first)
        #expect(shortcut.keyword == "amazon")
        #expect(shortcut.name == "amazon.com")
        #expect(shortcut.template == "https://www.amazon.com/s?i=aps&k=%s")
        #expect(shortcut.url(for: "usb c")?.absoluteString == "https://www.amazon.com/s?i=aps&k=usb%20c")
    }

    @Test func subdomainsBelongToTheSite() throws {
        var searches = SiteSearches()
        let learned = searches.learn(Self.form("https://en.wikipedia.org/wiki/Swift", "https://en.wikipedia.org/w/index.php",
                                         [("search", "koru")], search: "search"))
        #expect(learned)
        #expect(searches.shortcuts.first?.keyword == "wikipedia")
        #expect(searches.shortcuts.first?.name == "wikipedia.org")
    }

    @Test func tokensAreLeftOut() {
        var searches = SiteSearches()
        let token = String(repeating: "a", count: 64)
        searches.learn(Self.form("https://shop.example.com/", "https://shop.example.com/find",
                                 [("q", "shoes"), ("csrf", token)], search: "q"))
        #expect(searches.shortcuts.first?.template == "https://shop.example.com/find?q=%s")
    }

    @Test(arguments: [
        // Another site's form.
        ("https://blog.example.com/", "https://search.other.com/", "q"),
        // Not https.
        ("http://example.com/", "http://example.com/search", "q"),
        // Anyone's page on shared hosting.
        ("https://a.vercel.app/", "https://a.vercel.app/s", "q"),
        // The search field isn't sent.
        ("https://example.com/", "https://example.com/search", "missing"),
    ])
    func ignores(page: String, action: String, field: String) {
        var searches = SiteSearches()
        let learned = searches.learn(Self.form(page, action, [("q", "x")], search: field))
        #expect(!learned)
        #expect(searches.shortcuts.isEmpty)
    }

    @Test func latestFirstOnePerSite() {
        var searches = SiteSearches()
        searches.learn(Self.amazon)
        searches.learn(Self.form("https://github.com/", "https://github.com/search", [("q", "a")], search: "q"))
        searches.learn(Self.form("https://www.amazon.com/", "https://www.amazon.com/s", [("k", "b")], search: "k"))
        #expect(searches.shortcuts.map(\.keyword) == ["amazon", "github"])
        #expect(searches.shortcuts.first?.template == "https://www.amazon.com/s?k=%s")
    }

    @Test func keepsTheLatestSites() {
        var searches = SiteSearches()
        for i in 0...SiteSearches.maxSites {
            searches.learn(Self.form("https://site\(i).com/", "https://site\(i).com/s", [("q", "x")], search: "q"))
        }
        #expect(searches.shortcuts.count == SiteSearches.maxSites)
        #expect(searches.shortcuts.first?.keyword == "site\(SiteSearches.maxSites)")
    }

    // MARK: Tab in ⌘T

    private var learned: SiteSearches {
        var searches = SiteSearches()
        searches.learn(Self.form("https://www.etsy.com/", "https://www.etsy.com/search", [("q", "x")], search: "q"))
        // Learned on a site that already has a built-in keyword: the built-in one wins.
        searches.learn(Self.form("https://github.com/", "https://github.com/search", [("q", "x"), ("type", "code")], search: "q"))
        return searches
    }

    @Test(arguments: [
        ("yt", "yt"), ("YT", "yt"), ("youtube.com", "yt"), ("https://www.youtube.com/", "yt"),
        ("youtube", "yt"), ("etsy", "etsy"), ("etsy.com", "etsy"), ("amazon", "amazon"), ("github", "gh"),
    ])
    func tabSearches(typed: String, keyword: String) {
        let shortcuts = SearchShortcutSettings().including(learned)
        #expect(shortcuts.tabTarget(for: typed)?.keyword == keyword)
    }

    @Test(arguments: ["", "yt cats", "etsy ", "unknown", "ets"])
    func tabMovesOn(typed: String) {
        #expect(SearchShortcutSettings().including(learned).tabTarget(for: typed) == nil)
    }

    @Test func sharedHostingTeachesNothing() {
        var searches = SiteSearches()
        let learned = searches.learn(Self.form("https://someone.github.io/", "https://someone.github.io/search", [("q", "x")], search: "q"))
        #expect(!learned)
        #expect(SearchShortcutSettings().including(searches).tabTarget(for: "github")?.keyword == "gh")
    }

    @Test func forgetsOneSite() {
        var searches = learned
        let forgot = searches.forget("ETSY")
        #expect(forgot)
        let forgotAgain = searches.forget("etsy")
        #expect(!forgotAgain)
        #expect(searches.shortcuts.map(\.keyword) == ["github"])
    }

    @Test func removedBuiltInsStayRemoved() {
        var settings = SearchShortcutSettings()
        settings.remove("yt")
        var searches = SiteSearches()
        searches.learn(Self.form("https://www.youtube.com/", "https://www.youtube.com/results", [("search_query", "x")], search: "search_query"))
        #expect(settings.including(searches).tabTarget(for: "yt") == nil)
        #expect(settings.including(searches).tabTarget(for: "youtube")?.name == "youtube.com")
    }
}
