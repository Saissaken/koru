import Foundation
import Testing
@testable import BrowserCore

@Suite struct SplitTests {
    let t0 = Date(timeIntervalSince1970: 0)

    /// Widths equal to the last few digits, which sums and divisions don't keep exactly.
    func close(_ widths: [Double]?, _ expected: [Double]) -> Bool {
        guard let widths, widths.count == expected.count else { return false }
        return zip(widths, expected).allSatisfy { abs($0 - $1) < 1e-9 }
    }

    /// Three tabs a, b, c opened in order; a selected last, so c is the most recent other tab.
    func threeTabs() -> (TabList, Tab.ID, Tab.ID, Tab.ID) {
        var list = TabList()
        let a = list.open(Tab(), at: t0)
        let b = list.open(Tab(), at: t0.addingTimeInterval(1))
        let c = list.open(Tab(), at: t0.addingTimeInterval(2))
        list.select(a, at: t0.addingTimeInterval(3))
        return (list, a, b, c)
    }

    // MARK: Opening

    @Test func openWithoutIDUsesMostRecentOtherTab() {
        let (start, a, _, c) = threeTabs()
        var list = start
        #expect(list.splitCandidate == c)
        let opened = list.openSplit(at: t0.addingTimeInterval(10))
        #expect(opened)
        #expect(list.split == TabSplit(leading: a, trailing: c))
        #expect(list.split?.widths == [0.5, 0.5])
        #expect(list.selectedID == a)
        #expect(list.tab(c)?.lastActiveAt == t0.addingTimeInterval(10))
    }

    @Test func openWithExplicitID() {
        let (start, a, b, _) = threeTabs()
        var list = start
        let opened = list.openSplit(with: b)
        #expect(opened)
        #expect(list.split?.leading == a)
        #expect(list.split?.trailing == b)
    }

    @Test func openReplacesEarlierSplit() {
        let (start, a, b, c) = threeTabs()
        var list = start
        list.openSplit(with: b)
        list.openSplit(with: c)
        #expect(list.split == TabSplit(leading: a, trailing: c))
    }

    @Test func openClampsFraction() {
        let (start, _, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b, fraction: 0.95)
        #expect(close(list.split?.widths, [0.8, 0.2]))
    }

    @Test func openFailsWithoutASecondTab() {
        var empty = TabList()
        let openedEmpty = empty.openSplit()
        #expect(!openedEmpty)
        #expect(empty.split == nil)

        var single = TabList()
        single.open(Tab())
        #expect(single.splitCandidate == nil)
        let openedSingle = single.openSplit()
        #expect(!openedSingle)
        #expect(single.split == nil)
    }

    @Test func openFailsWithSameOrUnknownID() {
        let (start, a, _, _) = threeTabs()
        var list = start
        let withItself = list.openSplit(with: a)
        let withUnknown = list.openSplit(with: UUID())
        #expect(!withItself)
        #expect(!withUnknown)
        #expect(list.split == nil)
    }

    // MARK: What is on screen

    @Test func visibleWhileEitherSplitTabIsSelected() {
        let (start, a, b, c) = threeTabs()
        var list = start
        #expect(list.visibleSplit == nil)
        #expect(list.visibleIDs == [a])

        list.openSplit(with: c)
        #expect(list.visibleSplit == list.split)
        #expect(list.visibleIDs == [a, c])

        list.select(c)
        #expect(list.visibleIDs == [a, c])

        list.select(b)
        #expect(list.visibleSplit == nil)
        #expect(list.visibleIDs == [b])
        #expect(list.split != nil)

        list.select(a)
        #expect(list.visibleIDs == [a, c])
    }

    @Test func emptyListShowsNothing() {
        #expect(TabList().visibleIDs.isEmpty)
    }

    // MARK: Changing it

    @Test func swapFlipsSidesAndWidths() {
        let (start, a, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b, fraction: 0.25)
        list.swapSplit()
        #expect(list.split?.leading == b)
        #expect(list.split?.trailing == a)
        #expect(list.split?.widths == [0.75, 0.25])
        #expect(list.visibleIDs == [b, a])
    }

    @Test func swapWithoutSplitDoesNothing() {
        let (start, _, _, _) = threeTabs()
        var list = start
        list.swapSplit()
        #expect(list.split == nil)
    }

    @Test func resizeClamps() {
        let (start, _, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b)
        list.resizeSplit(to: 0.6)
        #expect(close(list.split?.widths, [0.6, 0.4]))
        list.resizeSplit(to: 0.05)
        #expect(close(list.split?.widths, [0.2, 0.8]))
        list.resizeSplit(to: 0.95)
        #expect(close(list.split?.widths, [0.8, 0.2]))
        list.resizeSplit(to: .nan)
        #expect(close(list.split?.widths, [0.8, 0.2]))
    }

    @Test func resizeWithoutSplitDoesNothing() {
        let (start, _, _, _) = threeTabs()
        var list = start
        list.resizeSplit(to: 0.3)
        #expect(list.split == nil)
    }

    @Test func closeSplitShowsOneTab() {
        let (start, a, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b)
        list.closeSplit()
        #expect(list.split == nil)
        #expect(list.visibleIDs == [a])
    }

    @Test func otherSide() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let split = TabSplit(leading: a, trailing: b)
        #expect(split.other(than: a) == b)
        #expect(split.other(than: b) == a)
        #expect(split.other(than: UUID()) == nil)
        // With more tabs, the next one to the right, going around.
        let three = try #require(TabSplit(ids: [a, b, c]))
        #expect(three.other(than: b) == c)
        #expect(three.other(than: c) == a)
    }

    // MARK: Closing tabs

    @Test func closingLeadingTabEndsSplit() {
        let (start, a, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b)
        list.close(a)
        #expect(list.split == nil)
    }

    @Test func closingTrailingTabEndsSplit() {
        let (start, a, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b)
        list.close(b)
        #expect(list.split == nil)
        #expect(list.visibleIDs == [a])
    }

    @Test func closingAnotherTabKeepsSplit() {
        let (start, a, b, c) = threeTabs()
        var list = start
        list.openSplit(with: b)
        list.close(c)
        #expect(list.split == TabSplit(leading: a, trailing: b))
    }

    // MARK: Saving

    @Test func codableRoundTripKeepsSplit() throws {
        let (start, _, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b, fraction: 0.3, at: t0.addingTimeInterval(5))
        let data = try JSONEncoder().encode(list)
        let decoded = try JSONDecoder().decode(TabList.self, from: data)
        #expect(decoded == list)
        #expect(close(decoded.split?.widths, [0.3, 0.7]))
    }

    @Test func decodingDropsSplitWithMissingTab() throws {
        let (start, _, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b)
        let data = try JSONEncoder().encode(list)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var split = try #require(object["split"] as? [String: Any])
        var ids = try #require(split["ids"] as? [String])
        ids[1] = UUID().uuidString
        split["ids"] = ids
        object["split"] = split
        let broken = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(TabList.self, from: broken)
        #expect(decoded.split == nil)
        #expect(decoded.tabs == list.tabs)
    }

    @Test func decodingDropsSplitOfOneTabWithItself() throws {
        let (start, a, b, _) = threeTabs()
        var list = start
        list.openSplit(with: b)
        let data = try JSONEncoder().encode(list)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var split = try #require(object["split"] as? [String: Any])
        split["ids"] = [a.uuidString, a.uuidString]
        object["split"] = split
        let broken = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(TabList.self, from: broken)
        #expect(decoded.split == nil)
    }

    @Test func oldJSONWithoutSplitDecodes() throws {
        let (list, a, _, _) = threeTabs()
        let data = try JSONEncoder().encode(list)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object.removeValue(forKey: "split")
        let old = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(TabList.self, from: old)
        #expect(decoded.split == nil)
        #expect(decoded.tabs == list.tabs)
        #expect(decoded.selectedID == a)
    }

    // MARK: Hibernation

    let now = Date(timeIntervalSince1970: 10_000)

    /// Three idle tabs; the last opened (c) is selected and shown beside a.
    func idleSplit() -> (TabList, Tab.ID, Tab.ID, Tab.ID) {
        let old = now.addingTimeInterval(-3600)
        var list = TabList()
        let a = list.open(Tab(), at: old)
        let b = list.open(Tab(), at: old)
        let c = list.open(Tab(), at: old)
        list.openSplit(with: a, at: old)
        return (list, a, b, c)
    }

    @Test func hibernationKeepsBothSplitTabsAwake() {
        let (list, a, b, c) = idleSplit()
        let result = Hibernation.tabsToHibernate(in: list, awake: [a, b, c], after: 15, now: now)
        #expect(result == [b])
    }

    @Test func hibernationSleepsSplitTabsWhenItIsNotOnScreen() {
        let (start, a, b, c) = idleSplit()
        var list = start
        list.select(b, at: now.addingTimeInterval(-3600))
        let result = Hibernation.tabsToHibernate(in: list, awake: [a, b, c], after: 15, now: now)
        #expect(result == [a, c])
    }

    @Test func backgroundProfilesCanSleepBothSplitTabs() {
        let (list, a, b, c) = idleSplit()
        let result = Hibernation.tabsToHibernate(in: list, awake: [a, b, c], after: 15, keepSelected: false, now: now)
        #expect(result == [a, b, c])
    }
}
