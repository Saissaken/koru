import Foundation
import Testing
@testable import BrowserCore

@Suite struct RecentlyClosedTabsTests {
    private func closed(_ name: String, container: UUID? = nil) -> ClosedTab {
        ClosedTab(tab: Tab(url: URL(string: "https://\(name).example/"), title: name, containerID: container), index: 0, previousID: nil)
    }

    @Test func keepsTheLatestTwentyFive() {
        var list = RecentlyClosedTabs()
        let tabs = (0..<30).map { closed("tab\($0)") }
        for tab in tabs { list.add(tab) }
        #expect(list.closed.count == RecentlyClosedTabs.maxCount)
        #expect(list.closed.first == tabs[5])
        #expect(list.latestFirst.first == tabs[29].tab)
    }

    @Test func reopensTheLatestOrOneByID() {
        let a = closed("a"), b = closed("b"), c = closed("c")
        var list = RecentlyClosedTabs([a, b, c])
        #expect(list.remove(b.tab.id) == b)
        #expect(list.remove(b.tab.id) == nil)
        #expect(list.popLast() == c)
        #expect(list.latestFirst == [a.tab])
    }

    @Test func listsATabOnce() {
        let a = closed("a"), b = closed("b")
        var list = RecentlyClosedTabs([a, b])
        list.add(a)
        #expect(list.latestFirst == [a.tab, b.tab])
    }

    @Test func forgetsARemovedContainersTabs() {
        let work = UUID()
        let a = closed("a", container: work), b = closed("b")
        var list = RecentlyClosedTabs([a, b])
        list.removeAll(inContainer: work)
        #expect(list.closed == [b])
        list.removeAll()
        #expect(list.isEmpty)
    }

    @Test func survivesARelaunch() throws {
        let a = closed("a", container: UUID())
        let b = ClosedTab(tab: Tab(url: URL(string: "https://b.example/"), title: "B"), index: 3, previousID: a.tab.id)
        let list = RecentlyClosedTabs([a, b])
        let decoded = try JSONDecoder().decode(RecentlyClosedTabs.self, from: JSONEncoder().encode(list))
        #expect(decoded == list)
    }

    @Test func trimsASavedListThatIsTooLong() throws {
        let json = try JSONEncoder().encode(["closed": (0..<40).map { closed("tab\($0)") }])
        let decoded = try JSONDecoder().decode(RecentlyClosedTabs.self, from: json)
        #expect(decoded.closed.count == RecentlyClosedTabs.maxCount)
        #expect(decoded.latestFirst.first?.title == "tab39")
    }

    @Test func restoresOnlyTabsThatCanComeBack() {
        let kept = UUID(), deleted = UUID()
        let open = closed("open"), plain = closed("plain")
        let inKept = closed("kept", container: kept), inDeleted = closed("deleted", container: deleted)
        let list = RecentlyClosedTabs([open, plain, inKept, inDeleted])
        let restored = list.restorable(openTabs: [open.tab.id], containers: [kept])
        #expect(restored.closed == [plain, inKept])
    }
}
