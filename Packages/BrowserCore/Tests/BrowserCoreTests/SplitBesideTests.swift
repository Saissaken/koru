import Foundation
import Testing
@testable import BrowserCore

/// A link opened beside the current tab, and synced scrolling.
@Suite struct SplitBesideTests {
    let t0 = Date(timeIntervalSince1970: 0)

    func threeTabs() -> (TabList, [Tab.ID]) {
        var list = TabList()
        let ids = (0..<3).map { list.open(Tab(), at: t0.addingTimeInterval(Double($0))) }
        list.select(ids[0], at: t0.addingTimeInterval(10))
        return (list, ids)
    }

    @Test func openBesideStartsASplitWithoutSelectingTheLink() throws {
        let (start, ids) = threeTabs()
        var list = start
        let result = list.openBeside(Tab(url: URL(string: "https://example.com")), at: t0)
        let opened = try #require(result)
        #expect(list.selectedID == ids[0])
        #expect(list.visibleIDs == [ids[0], opened])
        #expect(list.index(of: opened) == 1)
        #expect(list.tab(opened)?.openerID == ids[0])
    }

    @Test func openBesideGoesRightAfterTheSelectedTabInASplit() throws {
        let (start, ids) = threeTabs()
        var list = start
        list.addToSplit(ids[1])
        let result = list.openBeside(Tab(), at: t0)
        let opened = try #require(result)
        #expect(list.visibleIDs == [ids[0], opened, ids[1]])
    }

    @Test func openBesideReplacesASplitThatIsNotOnScreen() throws {
        let (start, ids) = threeTabs()
        var list = start
        list.addToSplit(ids[1])
        list.select(ids[2], at: t0)
        let result = list.openBeside(Tab(), at: t0)
        let opened = try #require(result)
        #expect(list.visibleIDs == [ids[2], opened])
    }

    @Test func openBesideOpensNothingWhenTheSplitIsFull() {
        var list = TabList()
        let ids = (0..<4).map { list.open(Tab(), at: t0.addingTimeInterval(Double($0))) }
        list.select(ids[0], at: t0)
        for id in ids.dropFirst() { list.addToSplit(id) }
        let before = list.tabs.count
        let opened = list.openBeside(Tab(), at: t0)
        #expect(opened == nil)
        #expect(list.tabs.count == before)
    }

    @Test func syncScrollNeedsASplitOnScreen() {
        let (start, _) = threeTabs()
        var list = start
        let syncs = list.setSplitScrollSync(true)
        #expect(syncs == nil)
    }

    @Test func syncScrollSwitchesAndKeepsThroughChanges() {
        let (start, ids) = threeTabs()
        var list = start
        list.addToSplit(ids[1])
        #expect(list.split?.syncsScroll == false)
        let first = list.setSplitScrollSync()
        #expect(first == true)
        list.addToSplit(ids[2])
        list.swapSplit()
        #expect(list.split?.syncsScroll == true)
        let second = list.setSplitScrollSync()
        #expect(second == false)
        let forced = list.setSplitScrollSync(false)
        #expect(forced == false)
    }

    @Test func syncScrollIsSavedAndOldSavesReadOff() throws {
        let a = UUID(), b = UUID()
        var split = try #require(TabSplit(ids: [a, b]))
        split.syncsScroll = true
        let decoded = try JSONDecoder().decode(TabSplit.self, from: JSONEncoder().encode(split))
        #expect(decoded.syncsScroll)
        let old = Data(#"{"ids":["\#(a.uuidString)","\#(b.uuidString)"],"widths":[0.5,0.5]}"#.utf8)
        let legacy = try JSONDecoder().decode(TabSplit.self, from: old)
        #expect(!legacy.syncsScroll)
    }

    @Test func aNewSplitDoesNotSync() {
        let (start, ids) = threeTabs()
        var list = start
        list.addToSplit(ids[1])
        list.setSplitScrollSync(true)
        list.openSplit(with: ids[2])
        #expect(list.split?.syncsScroll == false)
    }
}
