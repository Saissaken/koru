import Foundation
import Testing
@testable import BrowserCore

@Suite struct RecentTabsTests {
    let t0 = Date(timeIntervalSince1970: 0)

    struct Fixture {
        var list = TabList()
        var a = UUID(), b = UUID(), c = UUID()
    }

    /// Three tabs a, b, c opened and selected in that order, then a selected again.
    func threeTabs() -> Fixture {
        var f = Fixture()
        f.a = f.list.open(Tab(), at: t0)
        f.b = f.list.open(Tab(), at: t0.addingTimeInterval(1))
        f.c = f.list.open(Tab(), at: t0.addingTimeInterval(2))
        f.list.select(f.a, at: t0.addingTimeInterval(3))
        return f
    }

    @Test func recentOrderFollowsSelections() {
        let f = threeTabs()
        let list = f.list
        let (a, b, c) = (f.a, f.b, f.c)
        #expect(list.recentlyUsedIDs == [a, c, b])
    }

    @Test func closedTabsDropOut() {
        let f = threeTabs()
        var list = f.list
        let (a, b, c) = (f.a, f.b, f.c)
        list.close(c)
        #expect(list.recentlyUsedIDs == [a, b])
    }

    @Test func backgroundTabsComeAfterSelectedOnes() {
        let f = threeTabs()
        var list = f.list
        let (a, b, c) = (f.a, f.b, f.c)
        let d = list.open(Tab(lastActiveAt: t0.addingTimeInterval(9)), selecting: false)
        #expect(list.recentlyUsedIDs == [a, c, b, d])
    }

    @Test func recentOrderIsSaved() throws {
        let f = threeTabs()
        let list = f.list
        let (a, b, c) = (f.a, f.b, f.c)
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(list))
        #expect(decoded.recentlyUsedIDs == [a, c, b])
    }

    @Test func aQuickTapGoesBackToTheTabBefore() throws {
        let f = threeTabs()
        var list = f.list
        let (a, c) = (f.a, f.c)
        let first = try #require(RecentTabSwitch(order: list.recentlyUsedIDs, step: 1))
        #expect(first.picked == c)
        list.select(first.picked)
        let second = try #require(RecentTabSwitch(order: list.recentlyUsedIDs, step: 1))
        #expect(second.picked == a)
    }

    @Test func holdingWalksFurtherBackAndWraps() throws {
        let f = threeTabs()
        let list = f.list
        let (a, b) = (f.a, f.b)
        var walk = try #require(RecentTabSwitch(order: list.recentlyUsedIDs, step: 1))
        walk.move(by: 1)
        #expect(walk.picked == b)
        walk.move(by: 1)
        #expect(walk.picked == a)
        walk.move(by: -1)
        #expect(walk.picked == b)
        let reverse = try #require(RecentTabSwitch(order: list.recentlyUsedIDs, step: -1))
        #expect(reverse.picked == b)
    }

    @Test func oneTabHasNothingToSwitchTo() {
        #expect(RecentTabSwitch(order: [UUID()], step: 1) == nil)
    }

    @Test func visibleRangeKeepsThePickInView() throws {
        let ids = (0..<20).map { _ in UUID() }
        var walk = try #require(RecentTabSwitch(order: ids, step: 1))
        #expect(walk.visibleRange(limit: 9) == 0..<9)
        walk.move(by: 13)
        #expect(walk.visibleRange(limit: 9) == 10..<19)
        walk.move(by: 5)
        #expect(walk.visibleRange(limit: 9) == 11..<20)
        #expect(try #require(RecentTabSwitch(order: Array(ids.prefix(3)), step: 1)).visibleRange(limit: 9) == 0..<3)
    }

    @Test func positionAndAdjacentFollowTheGivenOrder() {
        let f = threeTabs()
        var list = f.list
        let (a, b, c) = (f.a, f.b, f.c)
        let sidebar = [b, c]
        list.select(position: 0, in: sidebar)
        #expect(list.selectedID == b)
        list.select(position: 8, in: sidebar)
        #expect(list.selectedID == c)
        list.selectAdjacent(offset: 1, in: sidebar)
        #expect(list.selectedID == b)
        list.select(a)
        list.selectAdjacent(offset: -1, in: sidebar)
        #expect(list.selectedID == c)
    }

    @Test func tabKeysAreDefaults() {
        let shortcuts = Shortcuts()
        func chord(_ text: String) -> KeyChord { KeyChord(parsing: text)! }
        #expect(shortcuts.invocation(for: chord("ctrl+tab")) == CommandInvocation(.tabsRecentNext))
        #expect(shortcuts.invocation(for: chord("ctrl+shift+tab")) == CommandInvocation(.tabsRecentPrevious))
        #expect(shortcuts.invocation(for: chord("opt+cmd+down")) == CommandInvocation(.tabsNext))
        #expect(shortcuts.invocation(for: chord("opt+cmd+up")) == CommandInvocation(.tabsPrevious))
        #expect(shortcuts.invocation(for: chord("cmd+1")) == CommandInvocation(.tabsSelectPosition, ["position": .integer(1)]))
    }
}
