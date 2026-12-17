import Foundation
import Testing
@testable import BrowserCore

@Suite struct HistoryGroupsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-12-17 at `hour`:`minute` UTC, or the day before.
    private func at(_ hour: Int, _ minute: Int = 0, dayBefore: Bool = false) -> Date {
        let components = DateComponents(year: 2026, month: 12, day: dayBefore ? 16 : 17, hour: hour, minute: minute)
        return calendar.date(from: components)!
    }

    private func entry(_ address: String, _ title: String, _ date: Date) -> HistoryEntry {
        HistoryEntry(url: URL(string: address)!, title: title, lastVisitedAt: date)
    }

    @Test func partsOfTheDay() {
        #expect(PartOfDay(hour: 0) == .night)
        #expect(PartOfDay(hour: 5) == .night)
        #expect(PartOfDay(hour: 6) == .morning)
        #expect(PartOfDay(hour: 12) == .afternoon)
        #expect(PartOfDay(hour: 18) == .evening)
        #expect(PartOfDay(hour: 23) == .evening)
    }

    @Test func groupsByDayPartAndSiteLatestFirst() {
        let history = BrowsingHistory(entries: [
            entry("https://www.news.example/a", "A", at(9, 10)),
            entry("https://news.example/b", "B", at(9, 30)),
            entry("https://docs.example/", "Docs", at(9, 20)),
            entry("https://news.example/c", "C", at(20)),
            entry("https://old.example/", "Old", at(14, dayBefore: true)),
        ])
        let days = history.grouped(calendar: calendar)
        #expect(days.map(\.day) == [at(0), at(0, dayBefore: true)])
        #expect(days[0].parts.map(\.part) == [.evening, .morning])
        #expect(days[0].parts[1].sites.map(\.site) == ["news.example", "docs.example"])
        #expect(days[0].parts[1].sites[0].entries.map(\.title) == ["B", "A"])
        #expect(days[1].parts.map(\.part) == [.afternoon])
    }

    @Test func searchesTitlesAndAddresses() {
        let history = BrowsingHistory(entries: [
            entry("https://news.example/a", "Café opens", at(9)),
            entry("https://docs.example/cafe", "Guide", at(10)),
            entry("https://other.example/", "Other", at(11)),
        ])
        let titles = history.grouped(matching: "cafe", calendar: calendar).flatMap(\.parts).flatMap(\.sites).flatMap(\.entries).map(\.title)
        #expect(titles == ["Guide", "Café opens"])
        #expect(history.grouped(matching: "nothing", calendar: calendar).isEmpty)
    }

    @Test func sectionArguments() {
        #expect(LibrarySection(argument: " Downloads ") == .downloads)
        #expect(LibrarySection(argument: "bookmarks") == nil)
    }
}
