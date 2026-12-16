import Foundation
import Testing
@testable import BrowserCore

/// Letters in order but apart: "nt" finds New Tab. Always below a prefix or substring match.
@Suite struct FuzzyMatchTests {
    let entries = CommandCatalog().entries { _ in [] }
    let t0 = Date(timeIntervalSince1970: 1_000)

    private func commandIDs(_ results: [CommandSuggestion]) -> [CommandID] {
        results.compactMap { if case .command(let entry) = $0 { entry.invocation.id } else { nil } }
    }

    private func match(_ query: String, in text: String) -> Fuzzy.Match? {
        Fuzzy.match(FuzzyQuery(query), in: text, masks: FuzzyMasks(text))
    }

    @Test func firstLettersOfWordsFindACommand() {
        let nt = CommandBarSearch.suggestions(for: "nt", tabs: [], commands: entries)
        #expect(commandIDs(nt).first == .tabsNew)
        #expect(commandIDs(nt).contains(.tabsNext))
        #expect(nt.first.map { if case .command = $0 { true } else { false } } == true)   // before the web search
        #expect(nt.contains(.search("nt")))

        let rct = CommandBarSearch.suggestions(for: "rct", tabs: [], commands: entries)
        #expect(commandIDs(rct).first == .tabsReopen)
    }

    @Test func acronymOfTheWholeTitle() {
        #expect(match("rct", in: "reopen closed tab")?.isAcronym == true)
        #expect(match("rc", in: "reopen closed tab")?.isAcronym == false)
        #expect(match("nt", in: "new tab")?.isAcronym == true)
    }

    @Test func prefixStillBeatsAnAcronym() {
        let tab = Tab(url: URL(string: "https://ntvnews.example"), title: "Evening News")
        let results = CommandBarSearch.suggestions(for: "nt", tabs: [tab], commands: entries)
        #expect(results.first?.id == "tab:\(tab.id.uuidString)")
    }

    @Test func lettersApartFindAPage() {
        let github = URL(string: "https://github.com/apple/swift")
        let score = CommandBarSearch.score(title: "GitHub", url: github, query: "gthb")
        #expect(score.map { (1...Fuzzy.pageCeiling).contains($0) } == true)
        #expect(CommandBarSearch.score(title: "GitHub", url: github, query: "gtx") == nil)
        // Spaces in the query don't have to match.
        #expect(CommandBarSearch.score(title: "New Tab", url: nil, query: "n t") != nil)
    }

    @Test func fuzzyRanksBelowEverySubstring() {
        let fuzzy = Tab(url: URL(string: "https://github.com"), title: "GitHub", lastActiveAt: t0.addingTimeInterval(10))
        let inAddress = Tab(url: URL(string: "https://notes.example/gthb"), title: "Notes", lastActiveAt: t0)
        let ids = CommandBarSearch.suggestions(for: "gthb", tabs: [fuzzy, inAddress]).map(\.id).filter { $0.hasPrefix("tab:") }
        #expect(ids == ["tab:\(inAddress.id.uuidString)", "tab:\(fuzzy.id.uuidString)"])
        #expect(CommandBarSearch.suggestions(for: "gthb", tabs: [fuzzy, inAddress]).first == .search("gthb"))
    }

    @Test func wordStartsBeatLettersInsideAWord() {
        let acronym = CommandBarSearch.score(title: "Reopen Closed Tab", url: nil, query: "rct")
        let inside = CommandBarSearch.score(title: "Rocket", url: nil, query: "rct")
        #expect(acronym != nil && inside != nil)
        #expect((acronym ?? 0) > (inside ?? 0))
    }

    @Test func shortTextOnlyMatchesWordStarts() {
        #expect(CommandBarSearch.score(title: "Inert", url: nil, query: "nt") == nil)
        #expect(CommandBarSearch.score(title: "New Tab", url: nil, query: "nt") != nil)
        // The first letter must start a word, whatever the length.
        #expect(CommandBarSearch.score(title: "Kebab Shop", url: nil, query: "bbs") == nil)
        // One letter never matches fuzzily.
        #expect(match("n", in: "new tab") == nil)
    }

    @Test func emptyBarAddsFrequentPagesNotOpen() {
        var history = BrowsingHistory()
        func visit(_ address: String, times: Int, from start: Double) {
            for i in 0..<times {
                history.record(URL(string: address)!, title: address, at: t0.addingTimeInterval(start + Double(i) * 60))
            }
        }
        visit("https://once.example/", times: 1, from: 10_000)
        visit("https://docs.example/a", times: 2, from: 0)
        visit("https://docs.example/b", times: 4, from: 1_000)   // same site as /a: only one shows
        visit("https://open.example/", times: 5, from: 2_000)    // open in a tab
        visit("https://news.example/", times: 2, from: 3_000)
        visit("https://mail.example/", times: 3, from: 4_000)
        visit("https://shop.example/", times: 2, from: 5_000)
        let tab = Tab(url: URL(string: "https://open.example/"), title: "Open", lastActiveAt: t0)

        let fresh = CommandBarSearch.suggestions(for: "", tabs: [tab], history: history)
        #expect(fresh.map(\.id) == [
            "tab:\(tab.id.uuidString)",
            "history:https://docs.example/b", "history:https://mail.example/", "history:https://shop.example/",
        ])
        let index = CommandBarIndex(tabs: [tab], history: history)
        #expect(CommandBarSearch.suggestions(for: " ", in: index) == fresh)
    }
}
