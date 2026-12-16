import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabFolderNestingTests {
    @Test func namesSplitIntoLevels() {
        #expect(TabFolder.parent(of: "A / B / C") == "A / B")
        #expect(TabFolder.parent(of: "A") == nil)
        #expect(TabFolder.leaf(of: "A / B / C") == "C")
        #expect(TabFolder.root(of: "A / B / C") == "A")
        #expect(TabFolder.ancestors(of: "A / B / C") == ["A", "A / B"])
        #expect(TabFolder.isInside("A / B", "A"))
        #expect(TabFolder.isInside("A", "A"))
        #expect(!TabFolder.isInside("AB", "A"))
        #expect(TabFolder.child(of: "A", toward: "A / B / C") == "A / B")
    }

    @Test func foldersAroundANestedOneAreListed() {
        let list = TabList(tabs: [Tab(folder: "Work / Docs / Old")])
        #expect(list.allFolders.map(\.name) == ["Work", "Work / Docs", "Work / Docs / Old"])
    }

    @Test func nestedFoldersShowInsideTheirFolder() {
        // Stored a, w1 (Work), d1 (Work / Docs), b, w2 (Work), d2 (Work / Docs).
        let tabs = [Tab(title: "a"), Tab(title: "w1", folder: "Work"), Tab(title: "d1", folder: "Work / Docs"),
                    Tab(title: "b"), Tab(title: "w2", folder: "Work"), Tab(title: "d2", folder: "Work / Docs")]
        var list = TabList(tabs: tabs, selectedID: tabs[0].id)
        list.createFolder(named: "Work / Empty")
        let layout = list.sidebarLayout(for: list.tabs)
        #expect(Self.describe(layout) == ["a @0", "[Work 4 @0]", "w1 @1", "[Docs 2 @1]", "d1 @2", "d2 @2", "w2 @1",
                                          "[Empty 0 @1]", "b @0"])
    }

    @Test func collapsedParentHidesNestedFolders() {
        let tabs = [Tab(title: "a"), Tab(title: "d", folder: "Work / Docs"), Tab(title: "b")]
        var list = TabList(tabs: tabs, selectedID: tabs[0].id)
        list.setFolder("Work", collapsed: true)
        #expect(Self.describe(list.sidebarLayout(for: list.tabs)) == ["a @0", "[Work 1 @0]", "b @0"])
        list.select(tabs[1].id)
        #expect(Self.describe(list.sidebarLayout(for: list.tabs)) == ["a @0", "[Work 1 @0]", "d @1", "b @0"])
        // The row shows, but nothing dropped under it goes into the hidden folder.
        let layout = list.sidebarLayout(for: list.tabs)
        #expect(list.folder(dropping: tabs[2].id, at: 2, in: layout) == nil)
    }

    @Test func moveFolderIntoAnother() {
        // a, x1 (X), y1 (Y), x2 (X / Inner).
        let tabs = [Tab(title: "a"), Tab(title: "x1", folder: "X"), Tab(title: "y1", folder: "Y"), Tab(title: "x2", folder: "X / Inner")]
        var list = TabList(tabs: tabs)
        #expect(list.moveFolder("X", into: "Y") == "Y / X")
        #expect(list.tabs.map(\.title) == ["a", "y1", "x1", "x2"])
        #expect(list.tabs.map(\.folder) == [nil, "Y", "Y / X", "Y / X / Inner"])
        #expect(list.allFolders.map(\.name) == ["Y", "Y / X", "Y / X / Inner"])
        #expect(Self.describe(list.sidebarLayout(for: list.tabs)) == ["a @0", "[Y 3 @0]", "y1 @1", "[X 2 @1]", "x1 @2",
                                                                      "[Inner 1 @2]", "x2 @3"])
    }

    @Test func moveFolderOutToTheTopLevel() {
        let tabs = [Tab(title: "d", folder: "Work / Docs"), Tab(title: "w", folder: "Work"), Tab(title: "a")]
        var list = TabList(tabs: tabs)
        #expect(list.moveFolder("Work / Docs", into: nil) == "Docs")
        // Right below the folder it came out of.
        #expect(list.tabs.map(\.title) == ["w", "d", "a"])
        #expect(list.tabs.map(\.folder) == ["Work", "Docs", nil])
    }

    @Test func moveFolderRefusesLoopsAndTakenNames() {
        var list = TabList(tabs: [Tab(folder: "A"), Tab(folder: "A / B"), Tab(folder: "C"), Tab(folder: "C / B")])
        let start = list
        #expect(list.moveFolder("A", into: "A / B") == nil)
        #expect(list.moveFolder("A", into: "A") == nil)
        #expect(list.moveFolder("A / B", into: "C") == nil)
        #expect(list.moveFolder("Nope", into: "C") == nil)
        #expect(list == start)
        #expect(list.moveFolder("A / B", into: "A") == "A / B")
        #expect(!list.canMoveFolder("A / B", into: "A"))
        #expect(!list.canMoveFolder("A / B", into: "C"))
        #expect(!list.canMoveFolder("A", into: nil))
        #expect(list.canMoveFolder("A / B", into: nil))
        list.createFolder(named: "B")
        #expect(!list.canMoveFolder("A / B", into: nil))
        #expect(list.canMoveFolder("C", into: "A / B"))
    }

    @Test func moveFolderIntoANewFolderMakesIt() {
        var list = TabList(tabs: [Tab(folder: "Docs")])
        #expect(list.moveFolder("Docs", into: "Work") == "Work / Docs")
        #expect(list.allFolders.map(\.name) == ["Work", "Work / Docs"])
    }

    @Test func moveFolderKeepsCollapsedState() {
        var list = TabList(tabs: [Tab(folder: "A"), Tab(folder: "B")])
        list.setFolder("A", collapsed: true)
        list.moveFolder("A", into: "B")
        #expect(list.folder(named: "B / A")?.isCollapsed == true)
    }

    @Test func tabIntoAParentGoesAfterItsNestedFolders() {
        let tabs = [Tab(title: "w", folder: "Work"), Tab(title: "d", folder: "Work / Docs"), Tab(title: "a")]
        var list = TabList(tabs: tabs)
        list.moveTab(tabs[2].id, toFolder: "Work")
        #expect(list.tabs.map(\.title) == ["w", "d", "a"])
        // Out of a nested folder: below the whole top-level folder.
        list.moveTab(tabs[1].id, toFolder: nil)
        #expect(list.tabs.map(\.title) == ["w", "a", "d"])
    }

    @Test func dropAboveANestedFoldersHeaderStaysInTheParent() {
        // [Work] w, [Docs] d: d's row carries Docs' header; dropping x there lands in Work, before d.
        let tabs = [Tab(title: "w", folder: "Work"), Tab(title: "d", folder: "Work / Docs"), Tab(title: "x")]
        let list = TabList(tabs: tabs)
        let layout = list.sidebarLayout(for: list.tabs)
        #expect(list.folder(dropping: tabs[2].id, at: 1, in: layout) == "Work")
        #expect(list.storedIndex(placing: tabs[2].id, at: 1, in: layout) == 1)
    }

    /// Headers as "[title count @depth]", rows as "title @depth", top to bottom.
    private static func describe(_ layout: SidebarLayout) -> [String] {
        let header = { (h: SidebarFolderHeader) in "[\(h.title) \(h.tabCount) @\(h.depth)]" }
        return layout.items.flatMap { $0.headers.map(header) + ["\($0.tab.title) @\($0.depth)"] } + layout.trailing.map(header)
    }
}
