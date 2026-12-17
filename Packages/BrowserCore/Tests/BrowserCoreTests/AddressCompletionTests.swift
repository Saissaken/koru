import Foundation
import Testing
@testable import BrowserCore

@Suite struct AddressCompletionTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func page(_ address: String, visits: Int = 1, minutesAgo: Double = 0) -> HistoryEntry {
        HistoryEntry(url: URL(string: address)!, title: "", lastVisitedAt: now.addingTimeInterval(-minutesAgo * 60), visitCount: visits)
    }

    private let completion = AddressCompletion(history: [
        page("https://en.wikipedia.org/wiki/Swift", visits: 5),
        page("https://www.wikihow.com/Tie-a-Tie", visits: 2),
        page("https://github.com/Saissaken/koru", visits: 9),
        page("https://github.com/apple/swift", visits: 3),
        page("https://www.bbc.co.uk/news", visits: 4),
        page("http://localhost:3000/admin", visits: 2),
        page("http://192.168.0.1/", visits: 2),
    ])

    @Test(arguments: [
        ("wiki", "wikipedia.org"),
        ("Wiki", "Wikipedia.org"),
        ("en.w", "en.wikipedia.org"),
        ("www.wiki", "www.wikipedia.org"),
        ("https://git", "https://github.com"),
        ("g", "github.com"),
        ("bbc", "bbc.co.uk"),
        ("local", "localhost:3000"),
        ("192.1", "192.168.0.1"),
        ("github.com/a", "github.com/apple/swift"),
        ("github.com/", "github.com/Saissaken/koru"),
        ("GitHub.com/sai", "GitHub.com/saissaken/koru"),
        ("localhost:3000/a", "localhost:3000/admin"),
    ])
    func completes(typed: String, expected: String) {
        #expect(completion.completion(for: typed) == expected)
    }

    @Test(arguments: ["", "wikipedia.org", "co.uk", "how to tie", "zzz", ".com", "168.0", "github.com/x"])
    func leavesAlone(typed: String) {
        #expect(completion.completion(for: typed) == nil)
    }

    @Test func onlyWhatOpensAgainAsVisited() {
        let sites = AddressCompletion(history: [
            Self.page("http://routerlogin.net/setup", visits: 9),
            Self.page("http://nas:5000/", visits: 9),
            Self.page("http://intranet/", visits: 9),
        ])
        #expect(sites.completion(for: "rou") == nil)
        #expect(sites.completion(for: "routerlogin.net/") == nil)
        #expect(sites.completion(for: "na") == nil)
        #expect(sites.completion(for: "intr") == nil)
    }

    @Test func mostVisitedSiteWins() {
        let sites = AddressCompletion(history: [
            Self.page("https://apple.com", visits: 1),
            Self.page("https://appleinsider.com/a", visits: 2),
            Self.page("https://appleinsider.com/b", visits: 2),
        ])
        #expect(sites.completion(for: "app") == "appleinsider.com")
    }

    @Test func latestVisitBreaksTies() {
        let sites = AddressCompletion(history: [
            Self.page("https://news.ycombinator.com", minutesAgo: 10),
            Self.page("https://newyorker.com", minutesAgo: 1),
        ])
        #expect(sites.completion(for: "new") == "newyorker.com")
    }

    @Test func openTabsCount() {
        let sites = AddressCompletion(openPages: [URL(string: "https://developer.apple.com/documentation")!])
        #expect(sites.completion(for: "dev") == "developer.apple.com")
        #expect(sites.completion(for: "appl") == "apple.com")
    }

    @Test func onlyWebPages() {
        let sites = AddressCompletion(openPages: [URL(string: "file:///Users/me/notes.html")!, URL(string: "about:blank")!])
        #expect(sites.completion(for: "u") == nil)
        #expect(sites.completion(for: "a") == nil)
    }

    @Test(arguments: [
        ("en.wikipedia.org", ["en.wikipedia.org", "wikipedia.org"]),
        ("a.b.example.com", ["a.b.example.com", "b.example.com", "example.com"]),
        ("news.bbc.co.uk", ["news.bbc.co.uk", "bbc.co.uk"]),
        ("shop.example.com.ar", ["shop.example.com.ar", "example.com.ar"]),
        ("10.0.0.1:8080", ["10.0.0.1:8080"]),
        ("example.com", ["example.com"]),
    ])
    func siteNames(site: String, expected: [String]) {
        #expect(AddressCompletion.siteNames(site) == expected)
    }

    // MARK: When the field completes

    @Test func typingCompletesAndKeepsCompleting() {
        var autofill = AddressAutofill()
        #expect(autofill.textChanged("w", completion: completion) == "wikipedia.org")
        // The field echoes the fill-in back: that isn't typing.
        #expect(autofill.textChanged("wikipedia.org", completion: completion) == nil)
        #expect(autofill.typed == "w")
        // Typing the next letter replaces the selection.
        #expect(autofill.textChanged("wi", completion: completion) == "wikipedia.org")
        #expect(autofill.textChanged("wikipedia.org", completion: completion) == nil)
        #expect(autofill.textChanged("wikih", completion: completion) == "wikihow.com")
    }

    @Test func deletingNeverCompletes() {
        var autofill = AddressAutofill()
        _ = autofill.textChanged("wiki", completion: completion)
        // Delete removes the selected fill-in, then letters.
        #expect(autofill.textChanged("wiki", completion: completion) == nil)
        #expect(autofill.textChanged("wik", completion: completion) == nil)
        #expect(autofill.textChanged("wi", completion: completion) == nil)
        #expect(autofill.textChanged("wik", completion: completion) == "wikipedia.org")
    }

    @Test func replacingTheOpeningAddressCompletes() {
        var autofill = AddressAutofill(text: "https://example.com/page")
        #expect(autofill.textChanged("g", completion: completion) == "github.com")
    }

    @Test func cancelledFillIsTyping() {
        var autofill = AddressAutofill()
        _ = autofill.textChanged("git", completion: completion)
        autofill.cancelFill()
        #expect(autofill.textChanged("github.com", completion: completion) == nil)
        #expect(autofill.typed == "github.com")
    }
}
