import Foundation
import Testing
@testable import BrowserCore

@Suite struct HistoryTests {
    let swift = URL(string: "https://www.swift.org/documentation/")!
    let wiki = URL(string: "https://en.wikipedia.org/wiki/Koru")!
    let t0 = Date(timeIntervalSince1970: 1000)

    @Test func recordsMostRecentFirst() {
        var history = BrowsingHistory()
        history.record(swift, title: "Swift", at: t0)
        history.record(wiki, title: "Koru", at: t0.addingTimeInterval(60))
        #expect(history.entries.map(\.url) == [wiki, swift])
    }

    @Test func revisitCountsOnceAndMovesToTop() {
        var history = BrowsingHistory()
        history.record(swift, title: "Swift", at: t0)
        history.record(wiki, title: "Koru", at: t0.addingTimeInterval(1))
        history.record(swift, title: "", at: t0.addingTimeInterval(5))      // reload: same visit
        history.record(swift, title: "Swift Docs", at: t0.addingTimeInterval(120))
        #expect(history.entries.count == 2)
        #expect(history.entries[0].url == swift)
        #expect(history.entries[0].visitCount == 2)
        #expect(history.entries[0].title == "Swift Docs")
    }

    @Test func ignoresNonWebPages() {
        var history = BrowsingHistory()
        history.record(URL(string: "about:blank")!, title: "", at: t0)
        history.record(URL(fileURLWithPath: "/tmp/a.html"), title: "", at: t0)
        #expect(history.entries.isEmpty)
    }

    @Test func capsEntries() {
        var history = BrowsingHistory()
        for i in 0..<(BrowsingHistory.maxEntries + 10) {
            history.record(URL(string: "https://example.com/\(i)")!, title: "", at: t0.addingTimeInterval(Double(i)))
        }
        #expect(history.entries.count == BrowsingHistory.maxEntries)
        #expect(history.entries.first?.url.absoluteString == "https://example.com/\(BrowsingHistory.maxEntries + 9)")
    }

    @Test func searchRanksSiteStartThenVisits() {
        var history = BrowsingHistory()
        history.record(wiki, title: "Koru - Wikipedia", at: t0)
        history.record(swift, title: "Documentation", at: t0.addingTimeInterval(60))
        #expect(history.search("sw").map(\.url) == [swift])
        #expect(history.search("koru").map(\.url) == [wiki])
        #expect(history.search("").map(\.url) == [swift, wiki])
        #expect(history.search("", excluding: [swift]).map(\.url) == [wiki])
    }

    @Test func removeAndClear() {
        var history = BrowsingHistory()
        history.record(swift, title: "Swift", at: t0)
        history.record(wiki, title: "Koru", at: t0)
        history.remove(swift)
        #expect(history.entries.map(\.url) == [wiki])
        history.clear()
        #expect(history.entries.isEmpty)
    }

    @Test func roundTripsThroughJSON() throws {
        var history = BrowsingHistory()
        history.record(swift, title: "Swift", at: t0)
        let data = try JSONEncoder().encode(history)
        #expect(try JSONDecoder().decode(BrowsingHistory.self, from: data) == history)
    }

    @Test func commandBarOffersHistoryNotOpenInTabs() {
        var history = BrowsingHistory()
        history.record(swift, title: "Swift", at: t0)
        history.record(wiki, title: "Koru - Wikipedia", at: t0)
        let open = Tab(url: wiki, title: "Koru - Wikipedia", lastActiveAt: t0)
        let ids = CommandBarSearch.suggestions(for: "swift", tabs: [open], history: history).map(\.id)
        #expect(ids.first == "history:\(swift.absoluteString)")   // starts the site: beats the generic search
        let koru = CommandBarSearch.suggestions(for: "koru", tabs: [open], history: history).map(\.id)
        #expect(!koru.contains("history:\(wiki.absoluteString)"))
        #expect(koru.first == "tab:\(open.id.uuidString)")
    }
}
