import Foundation
import Testing
@testable import BrowserCore

/// Split views of three and four tabs: adding, closing, resizing and saving.
@Suite struct SplitMoreTabsTests {
    let t0 = Date(timeIntervalSince1970: 0)

    /// Five tabs opened in order; the first selected last, so the fifth is the most recent other tab.
    func fiveTabs() -> (TabList, [Tab.ID]) {
        var list = TabList()
        let ids = (0..<5).map { list.open(Tab(), at: t0.addingTimeInterval(Double($0))) }
        list.select(ids[0], at: t0.addingTimeInterval(10))
        return (list, ids)
    }

    func close(_ widths: [Double]?, _ expected: [Double]) -> Bool {
        guard let widths, widths.count == expected.count else { return false }
        return zip(widths, expected).allSatisfy { abs($0 - $1) < 1e-9 }
    }

    // MARK: Adding

    @Test func addWithoutSplitStartsOne() {
        let (start, ids) = fiveTabs()
        var list = start
        let added = list.addToSplit(ids[2])
        #expect(added)
        #expect(list.visibleIDs == [ids[0], ids[2]])
    }

    @Test func addAtTheLeftEdgeWithoutSplit() {
        let (start, ids) = fiveTabs()
        var list = start
        list.addToSplit(ids[2], position: 0)
        #expect(list.visibleIDs == [ids[2], ids[0]])
    }

    @Test func addGoesRightByDefaultAndEvensWidths() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        let added = list.addToSplit(ids[2])
        #expect(added)
        #expect(list.visibleIDs == [ids[0], ids[1], ids[2]])
        #expect(close(list.split?.widths, [1 / 3.0, 1 / 3.0, 1 / 3.0]))
    }

    @Test func addAtAPosition() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        list.addToSplit(ids[2], position: 1)
        #expect(list.visibleIDs == [ids[0], ids[2], ids[1]])
        list.addToSplit(ids[3], position: 99)
        #expect(list.visibleIDs == [ids[0], ids[2], ids[1], ids[3]])
    }

    @Test func addKeepsTheOtherTabsProportions() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1], fraction: 0.75)
        list.addToSplit(ids[2])
        // The new tab gets a third; the first two keep their 3:1.
        #expect(close(list.split?.widths, [0.5, 1 / 6.0, 1 / 3.0]))
    }

    @Test func addWithoutIDUsesMostRecentTabNotOnScreen() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[4])
        #expect(list.splitCandidate == ids[3])
        list.addToSplit()
        #expect(list.visibleIDs == [ids[0], ids[4], ids[3]])
    }

    @Test func fourIsTheMost() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        list.addToSplit(ids[2])
        list.addToSplit(ids[3])
        #expect(list.split?.isFull == true)
        let fifth = list.addToSplit(ids[4])
        #expect(!fifth)
        #expect(list.visibleIDs.count == 4)
    }

    @Test func addRefusesATabAlreadyShown() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        let again = list.addToSplit(ids[1])
        let selected = list.addToSplit(ids[0])
        let unknown = list.addToSplit(UUID())
        #expect(!again && !selected && !unknown)
        #expect(list.visibleIDs == [ids[0], ids[1]])
    }

    @Test func addFromAnotherTabReplacesTheHiddenSplit() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        list.select(ids[2])
        list.addToSplit(ids[3])
        #expect(list.split?.ids == [ids[2], ids[3]])
    }

    // MARK: Closing tabs

    @Test func closingOneOfThreeKeepsTheOthers() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        list.addToSplit(ids[2])
        list.close(ids[1])
        #expect(list.split?.ids == [ids[0], ids[2]])
        // Its width went to the tab on its left.
        #expect(close(list.split?.widths, [2 / 3.0, 1 / 3.0]))
    }

    @Test func closingTheFirstGivesItsWidthToTheRight() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let split = try #require(TabSplit(ids: [a, b, c], widths: [0.5, 0.25, 0.25]))
        let left = try #require(split.removing(a))
        #expect(left.ids == [b, c])
        #expect(close(left.widths, [0.75, 0.25]))
        #expect(split.removing(UUID()) == split)
    }

    // MARK: Resizing

    @Test func movingAMiddleDividerChangesOnlyItsTwoTabs() throws {
        var split = try #require(TabSplit(ids: [UUID(), UUID(), UUID(), UUID()]))
        #expect(split.position(ofDivider: 2) == 0.5)
        split.moveDivider(2, to: 0.6)
        #expect(close(split.widths, [0.25, 0.35, 0.15, 0.25]))
        #expect(close(split.position(ofDivider: 2).map { [$0] }, [0.6]))
    }

    @Test func dividersStopAtTheNarrowestWidth() throws {
        var split = try #require(TabSplit(ids: [UUID(), UUID(), UUID(), UUID()]))
        #expect(split.minWidth == 0.1)
        split.moveDivider(1, to: 0)
        #expect(close(split.widths, [0.1, 0.4, 0.25, 0.25]))
        split.moveDivider(3, to: 1)
        #expect(close(split.widths, [0.1, 0.4, 0.4, 0.1]))
    }

    @Test func unknownDividersDoNothing() throws {
        var split = try #require(TabSplit(ids: [UUID(), UUID()]))
        let moved0 = split.moveDivider(0, to: 0.3)
        let moved2 = split.moveDivider(2, to: 0.3)
        let movedNaN = split.moveDivider(1, to: .infinity)
        #expect(!moved0 && !moved2 && !movedNaN)
        #expect(split.widths == [0.5, 0.5])
        #expect(split.position(ofDivider: 0) == nil)
    }

    @Test func equalizeEvensThemOut() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1], fraction: 0.7)
        list.addToSplit(ids[2])
        list.equalizeSplit()
        #expect(close(list.split?.widths, [1 / 3.0, 1 / 3.0, 1 / 3.0]))
    }

    @Test func listResizeByDivider() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        list.addToSplit(ids[2])
        let moved = list.resizeSplit(divider: 2, to: 0.5)
        let missing = list.resizeSplit(divider: 3, to: 0.5)
        #expect(moved && !missing)
        #expect(close(list.split?.widths, [1 / 3.0, 1 / 6.0, 0.5]))
    }

    @Test func swapReversesEveryTab() {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        list.addToSplit(ids[2])
        list.swapSplit()
        #expect(list.visibleIDs == [ids[2], ids[1], ids[0]])
    }

    // MARK: Making one

    @Test func invalidSplitsAreRefused() {
        let a = UUID()
        #expect(TabSplit(ids: [a]) == nil)
        #expect(TabSplit(ids: [a, a]) == nil)
        #expect(TabSplit(ids: (0..<5).map { _ in UUID() }) == nil)
    }

    @Test func badWidthsAreEvenedOut() {
        let ids = [UUID(), UUID(), UUID()]
        let even = [1 / 3.0, 1 / 3.0, 1 / 3.0]
        #expect(TabSplit(ids: ids, widths: [1, 1])?.widths == even)
        #expect(TabSplit(ids: ids, widths: [0.5, -1, 0.5])?.widths == even)
        // Widths that don't add up to 1 are scaled; too narrow ones are widened.
        #expect(close(TabSplit(ids: ids, widths: [2, 1, 1])?.widths, [0.5, 0.25, 0.25]))
        let widened = TabSplit(ids: ids, widths: [0.98, 0.01, 0.01])?.widths.map { ($0 * 1000).rounded() / 1000 }
        #expect(widened == [0.733, 0.133, 0.133])
    }

    // MARK: Saving

    @Test func roundTripKeepsFourTabs() throws {
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1])
        list.addToSplit(ids[2])
        list.addToSplit(ids[3])
        list.resizeSplit(divider: 1, to: 0.15)
        let decoded = try JSONDecoder().decode(TabList.self, from: try JSONEncoder().encode(list))
        #expect(decoded == list)
        #expect(decoded.split?.count == 4)
    }

    @Test func splitSavedWithTwoSidesStillOpens() throws {
        let (start, ids) = fiveTabs()
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(start)) as? [String: Any])
        object["split"] = ["leading": ids[0].uuidString, "trailing": ids[1].uuidString, "fraction": 0.3]
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.split?.ids == [ids[0], ids[1]])
        #expect(close(decoded.split?.widths, [0.3, 0.7]))
        #expect(decoded.tabs == start.tabs)
    }

    @Test func brokenSplitIsDroppedNotTheTabs() throws {
        let (start, ids) = fiveTabs()
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(start)) as? [String: Any])
        object["split"] = ["ids": (0..<5).map { ids[$0].uuidString }]
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.split == nil)
        #expect(decoded.tabs == start.tabs)
    }

    // MARK: Hibernation

    @Test func everyTabOfTheSplitStaysAwake() {
        let now = t0.addingTimeInterval(10_000)
        let (start, ids) = fiveTabs()
        var list = start
        list.openSplit(with: ids[1], at: t0)
        list.addToSplit(ids[2], at: t0)
        list.addToSplit(ids[3], at: t0)
        let result = Hibernation.tabsToHibernate(in: list, awake: Set(ids), after: 15, now: now)
        #expect(Set(result) == [ids[4]])
    }
}
