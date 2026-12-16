import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabSelectionTests {
    private let ids = (0..<5).map { _ in UUID() }

    @Test func firstCommandClickAlsoPicksTheCurrentTab() {
        var selection = TabSelection()
        selection.toggle(ids[2], current: ids[0])
        #expect(selection.ids(in: ids) == [ids[0], ids[2]])
        #expect(selection.anchor == ids[2])
    }

    @Test func commandClickTakesAPickedTabOut() {
        var selection = TabSelection()
        selection.toggle(ids[1], current: ids[0])
        selection.toggle(ids[1], current: ids[0])
        #expect(selection.ids(in: ids) == [ids[0]])
        selection.toggle(ids[0], current: ids[0])
        #expect(selection.isEmpty)
        #expect(selection.anchor == nil)
    }

    @Test func commandClickOnTheCurrentTabAloneStartsWithIt() {
        var selection = TabSelection()
        selection.toggle(ids[0], current: ids[0])
        #expect(selection.ids(in: ids) == [ids[0]])
    }

    @Test func shiftClickPicksTheRangeFromTheCurrentTab() {
        var selection = TabSelection()
        selection.extend(to: ids[3], current: ids[1], in: ids)
        #expect(selection.ids(in: ids) == [ids[1], ids[2], ids[3]])
        // Upward too, and a second ⇧-click moves the end, not the start.
        selection.extend(to: ids[0], current: ids[1], in: ids)
        #expect(selection.ids(in: ids) == [ids[0], ids[1]])
    }

    @Test func shiftClickStartsFromTheTabClickedLast() {
        var selection = TabSelection()
        selection.toggle(ids[3], current: ids[0])
        selection.extend(to: ids[4], current: ids[0], in: ids)
        #expect(selection.ids(in: ids) == [ids[3], ids[4]])
    }

    @Test func shiftClickOnATabNotShownToggles() {
        var selection = TabSelection()
        let hidden = UUID()
        selection.extend(to: hidden, current: ids[0], in: ids)
        #expect(selection.contains(hidden))
        #expect(selection.contains(ids[0]))
    }

    @Test func closedTabsAreSkipped() {
        var selection = TabSelection()
        selection.extend(to: ids[2], current: ids[0], in: ids)
        let remaining = [ids[0], ids[2], ids[3]]
        #expect(selection.ids(in: remaining) == [ids[0], ids[2]])
    }

    @Test func aRowOutsideTheSelectionActsAlone() {
        var selection = TabSelection()
        selection.extend(to: ids[1], current: ids[0], in: ids)
        #expect(selection.targets(for: ids[1], in: ids) == [ids[0], ids[1]])
        #expect(selection.targets(for: ids[4], in: ids) == [ids[4]])
        selection.clear()
        #expect(selection.targets(for: ids[1], in: ids) == [ids[1]])
    }

    @Test func aMovedTabKeepsItsPageAndNameButNotItsFolder() {
        let opener = UUID()
        let tab = Tab(url: URL(string: "https://example.com"), title: "Example", folder: "Work", openerID: opener, customTitle: "Mine")
        let moved = tab.movedToAnotherProfile()
        #expect(moved.id != tab.id)
        #expect(moved.url == tab.url)
        #expect(moved.title == "Example")
        #expect(moved.customTitle == "Mine")
        #expect(moved.folder == nil)
        #expect(moved.openerID == nil)
    }
}
