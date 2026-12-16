import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabArchiveTests {
    let now = Date(timeIntervalSince1970: 1_000_000)

    private func hoursAgo(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

    /// Three tabs: one used just now (selected), one 13 hours ago, one 2 days ago.
    private func list() -> (TabList, fresh: Tab, halfDay: Tab, old: Tab) {
        let fresh = Tab(url: URL(string: "https://fresh.example/"), title: "Fresh")
        let halfDay = Tab(url: URL(string: "https://half.example/"), title: "Half")
        let old = Tab(url: URL(string: "https://old.example/"), title: "Old")
        var list = TabList()
        list.open(old, selecting: false, at: hoursAgo(48))
        list.open(halfDay, selecting: false, at: hoursAgo(13))
        list.open(fresh, at: now)
        // `open` without selecting keeps the date passed in the tab itself.
        list.update(old.id) { $0.lastActiveAt = hoursAgo(48) }
        list.update(halfDay.id) { $0.lastActiveAt = hoursAgo(13) }
        return (list, fresh, halfDay, old)
    }

    @Test func archivesOnlyTabsUnusedLongerThanTheSetting() {
        let (tabs, _, halfDay, old) = list()
        #expect(TabArchive.tabsToArchive(in: tabs, after: .twelveHours, now: now) == [old.id, halfDay.id])
        #expect(TabArchive.tabsToArchive(in: tabs, after: .day, now: now) == [old.id])
        #expect(TabArchive.tabsToArchive(in: tabs, after: .week, now: now).isEmpty)
        #expect(TabArchive.tabsToArchive(in: tabs, after: .never, now: now).isEmpty)
    }

    @Test func neverArchivesTabsOnScreenOrProtected() {
        var (tabs, _, halfDay, old) = list()
        tabs.select(old.id, at: hoursAgo(48))
        #expect(TabArchive.tabsToArchive(in: tabs, after: .twelveHours, protected: [halfDay.id], now: now).isEmpty)
    }

    @Test func addingKeepsLatestFirstAndOnePerPage() {
        var archive = TabArchive()
        let a = Tab(url: URL(string: "https://a.example/"), title: "A")
        let b = Tab(url: URL(string: "https://b.example/"), title: "B")
        let a2 = Tab(url: URL(string: "https://a.example/"), title: "A again")
        archive.add(ClosedTab(tab: a, index: 0, previousID: nil), at: hoursAgo(3))
        archive.add(ClosedTab(tab: b, index: 1, previousID: a.id), at: hoursAgo(2))
        archive.add(ClosedTab(tab: a2, index: 0, previousID: nil), at: hoursAgo(1))
        #expect(archive.tabs.map(\.id) == [a2.id, b.id])
        #expect(archive.tabs[1].previousID == a.id)
    }

    @Test func removeTakesATabOut() {
        var archive = TabArchive()
        let a = Tab(url: URL(string: "https://a.example/"), title: "A")
        archive.add(ClosedTab(tab: a, index: 2, previousID: nil), at: now)
        let removed = archive.remove(a.id)
        #expect(removed?.closedTab.index == 2)
        #expect(archive.isEmpty)
        let again = archive.remove(a.id)
        #expect(again == nil)
    }

    @Test func pruneForgetsTabsPastThirtyDays() {
        var archive = TabArchive()
        let kept = Tab(url: URL(string: "https://kept.example/"))
        let gone = Tab(url: URL(string: "https://gone.example/"))
        archive.add(ClosedTab(tab: gone, index: 0, previousID: nil), at: hoursAgo(31 * 24))
        archive.add(ClosedTab(tab: kept, index: 0, previousID: nil), at: hoursAgo(29 * 24))
        let pruned = archive.prune(now: now)
        #expect(pruned)
        #expect(archive.tabs.map(\.id) == [kept.id])
        let prunedAgain = archive.prune(now: now)
        #expect(!prunedAgain)
    }

    @Test func keepsAtMostTheLimit() {
        var archive = TabArchive()
        for i in 0..<(TabArchive.maxCount + 5) {
            archive.add(ClosedTab(tab: Tab(url: URL(string: "https://\(i).example/")), index: 0, previousID: nil), at: now)
        }
        #expect(archive.tabs.count == TabArchive.maxCount)
    }

    @Test func roundTripsAndRestoresInPlace() throws {
        var (tabs, _, halfDay, _) = list()
        var archive = TabArchive()
        let closing = tabs.closeRemembering(halfDay.id, at: now)
        let closed = try #require(closing)
        archive.add(closed, at: now)
        let decoded = try JSONDecoder().decode(TabArchive.self, from: JSONEncoder().encode(archive))
        #expect(decoded == archive)
        let removed = archive.remove(halfDay.id)
        let back = try #require(removed)
        tabs.restore(back.closedTab, at: now)
        #expect(tabs.tabs.map(\.id)[1] == halfDay.id)
        #expect(tabs.selectedID == halfDay.id)
    }

    @Test func readsTheArgument() {
        #expect(ArchiveAfter(argument: "12H") == .twelveHours)
        #expect(ArchiveAfter(argument: " 1w ") == .week)
        #expect(ArchiveAfter(argument: "never") == .never)
        #expect(ArchiveAfter(argument: "3d") == nil)
    }

    @Test func settingsDefaultToTwelveHoursAndDecodeOldFiles() throws {
        #expect(BrowserSettings().archiveAfter == .twelveHours)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"hibernateAfterMinutes": 30}"#.utf8))
        #expect(old.archiveAfter == .twelveHours)
    }

    @Test func commandBarFindsArchivedTabsWhileTyping() {
        let open = Tab(url: URL(string: "https://github.com/apple/swift"), title: "apple/swift")
        let figma = Tab(url: URL(string: "https://www.figma.com/file/1"), title: "Figma: Koru icons")
        let results = CommandBarSearch.suggestions(for: "figma", tabs: [open], archived: [figma])
        #expect(results.first?.id == "archived:\(figma.id.uuidString)")
        // With nothing typed the Archive stays out of the way.
        let empty = CommandBarSearch.suggestions(for: "", tabs: [open], archived: [figma])
        #expect(!empty.contains { $0.id.hasPrefix("archived:") })
    }

    @Test func archiveListMatchesOnlyArchivedTabs() {
        let a = Tab(url: URL(string: "https://a.example/"), title: "Alpha")
        let b = Tab(url: URL(string: "https://b.example/"), title: "Beta")
        #expect(CommandBarSearch.archivedTabs(matching: "", in: [a, b]).map(\.id) == ["archived:\(a.id.uuidString)", "archived:\(b.id.uuidString)"])
        #expect(CommandBarSearch.archivedTabs(matching: "beta", in: [a, b]).map(\.id) == ["archived:\(b.id.uuidString)"])
    }
}
