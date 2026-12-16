import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabFoldersTests {
    /// Tabs a, b, c, d; b and c in "Work".
    private func sample() -> (TabList, [Tab.ID]) {
        let tabs = [Tab(title: "a"), Tab(title: "b", folder: "Work"), Tab(title: "c", folder: "Work"), Tab(title: "d")]
        return (TabList(tabs: tabs, selectedID: tabs[0].id), tabs.map(\.id))
    }

    @Test func createGivesUniqueNames() {
        var list = TabList()
        #expect(list.createFolder() == "New Folder")
        #expect(list.createFolder() == "New Folder 2")
        #expect(list.createFolder(named: "  Work ") == "Work")
        #expect(list.createFolder(named: "Work") == "Work 2")
        #expect(list.allFolders.map(\.name) == ["New Folder", "New Folder 2", "Work", "Work 2"])
    }

    @Test func foldersTabsNameAreListedWithoutBeingSaved() {
        let (list, _) = sample()
        #expect(list.folders.isEmpty)
        #expect(list.allFolders == [TabFolder(name: "Work")])
    }

    @Test func renameMovesTabsAndNestedFolders() {
        var list = TabList(tabs: [Tab(folder: "Work"), Tab(folder: "Work / Docs"), Tab(folder: "Workshop")])
        #expect(list.renameFolder("Work", to: "Job") == true)
        #expect(list.tabs.map(\.folder) == ["Job", "Job / Docs", "Workshop"])
        #expect(list.renameFolder("Job", to: "Workshop") == false)
        #expect(list.renameFolder("Job", to: "  ") == false)
        #expect(list.renameFolder("Nope", to: "Other") == false)
    }

    @Test func deleteKeepsTabsOneLevelUp() {
        var list = TabList(tabs: [Tab(folder: "Work"), Tab(folder: "Work / Docs"), Tab(folder: "Work / Docs / Old"), Tab()])
        #expect(list.deleteFolder("Work / Docs") == true)
        #expect(list.tabs.map(\.folder) == ["Work", "Work", "Work / Old", nil])
        #expect(list.deleteFolder("Work") == true)
        #expect(list.tabs.map(\.folder) == [nil, nil, "Old", nil])
        #expect(list.allFolders.map(\.name) == ["Old"])
        #expect(list.tabs.count == 4)
        #expect(list.deleteFolder("Work") == false)
    }

    @Test func collapseToggles() {
        var list = TabList()
        list.createFolder(named: "Work")
        #expect(list.setFolder("Work") == true)
        #expect(list.setFolder("Work") == false)
        #expect(list.setFolder("Work", collapsed: false) == false)
        #expect(list.setFolder("Nope") == nil)
    }

    @Test func movingIntoAFolderKeepsItsTabsTogether() {
        let (start, ids) = sample()
        var list = start
        list.moveTab(ids[3], toFolder: "Work")
        #expect(list.tabs.map(\.id) == [ids[0], ids[1], ids[2], ids[3]])
        list.moveTab(ids[0], toFolder: "Work")
        #expect(list.tabs.map(\.id) == [ids[1], ids[2], ids[3], ids[0]])
        #expect(list.tabs.allSatisfy { $0.folder == "Work" })
    }

    @Test func movingOutLandsBelowTheFolder() {
        let (start, ids) = sample()
        var list = start
        list.moveTab(ids[1], toFolder: nil)
        #expect(list.tabs.map(\.id) == [ids[0], ids[2], ids[1], ids[3]])
        #expect(list.tab(ids[1])?.folder == nil)
    }

    @Test func movingToANewFolderMakesIt() {
        let (start, ids) = sample()
        var list = start
        list.moveTab(ids[0], toFolder: "Reading")
        #expect(list.tab(ids[0])?.folder == "Reading")
        #expect(list.allFolders.map(\.name) == ["Work", "Reading"])
    }

    @Test func setFolderKeepsThePlace() {
        let (start, ids) = sample()
        var list = start
        list.setFolder(of: ids[3], to: "Later")
        list.setFolder(of: ids[1], to: "")
        #expect(list.tabs.map(\.id) == ids)
        #expect(list.tabs.map(\.folder) == [nil, nil, "Work", "Later"])
    }

    @Test func dropTakesTheFolderOfTheRowAbove() {
        let (list, ids) = sample()
        let layout = list.sidebarLayout(for: list.tabs)
        // d dragged among a, [Work] b, c.
        #expect(list.folder(dropping: ids[3], at: 0, in: layout) == nil)
        #expect(list.folder(dropping: ids[3], at: 1, in: layout) == nil)
        #expect(list.folder(dropping: ids[3], at: 2, in: layout) == "Work")
        #expect(list.folder(dropping: ids[3], at: 3, in: layout) == "Work")
        // c, already in Work, can go first in it; d can't get there from outside.
        #expect(list.folder(dropping: ids[2], at: 1, in: layout) == "Work")
    }

    @Test func dropNeverLandsInACollapsedFolder() {
        let (start, ids) = sample()
        var list = start
        list.select(ids[2])
        list.setFolder("Work", collapsed: true)
        let layout = list.sidebarLayout(for: list.tabs)
        #expect(layout.tabs.map(\.title) == ["a", "c", "d"])
        #expect(list.folder(dropping: ids[3], at: 2, in: layout) == nil)
    }

    @Test func dropAboveAHeaderGoesAboveTheFolder() {
        // Stored x, a, w1, w2, b; Work collapsed: the sidebar shows x, a, [Work] b.
        let tabs = [Tab(title: "x"), Tab(title: "a"), Tab(title: "w1", folder: "Work"), Tab(title: "w2", folder: "Work"), Tab(title: "b")]
        var list = TabList(tabs: tabs, selectedID: tabs[0].id)
        list.setFolder("Work", collapsed: true)
        let layout = list.sidebarLayout(for: list.tabs)
        #expect(layout.items.map(\.tab.title) == ["x", "a", "b"])
        // x dragged under a, above [Work]: before w1, not before b.
        list.move(tabs[0].id, to: list.storedIndex(placing: tabs[0].id, at: 1, in: layout))
        #expect(list.tabs.map(\.title) == ["a", "x", "w1", "w2", "b"])
    }

    @Test func storedIndexFollowsTheShownOrder() {
        // Stored w1, x, w2: shown [Work] w1, w2, x.
        let tabs = [Tab(title: "w1", folder: "Work"), Tab(title: "x"), Tab(title: "w2", folder: "Work")]
        let list = TabList(tabs: tabs)
        let layout = list.sidebarLayout(for: list.tabs)
        #expect(layout.tabs.map(\.title) == ["w1", "w2", "x"])
        // x to the top, above [Work]: before w1.
        #expect(list.storedIndex(placing: tabs[1].id, at: 0, in: layout) == 0)
        // x to the end.
        #expect(list.storedIndex(placing: tabs[1].id, at: 2, in: layout) == 2)
    }

    @Test func renameRefusesANameANestedFolderWouldTake() {
        var list = TabList(tabs: [Tab(folder: "A"), Tab(folder: "A / X"), Tab(folder: "B / X")])
        #expect(list.renameFolder("A", to: "B") == false)
        #expect(list.tabs.map(\.folder) == ["A", "A / X", "B / X"])
    }

    @Test func rowsGroupEachFolderUnderItsHeader() {
        var list = TabList(tabs: [Tab(title: "a", folder: "Work"), Tab(title: "b"), Tab(title: "c", folder: "Work")])
        list.createFolder(named: "Empty")
        #expect(Self.describe(list.sidebarLayout(for: list.tabs)) == ["[Work 2]", "a", "c", "b", "[Empty 0]"])
    }

    @Test func collapsedFolderShowsOnlyTheSelectedTab() {
        let (start, ids) = sample()
        var list = start
        list.setFolder("Work", collapsed: true)
        #expect(Self.describe(list.sidebarLayout(for: list.tabs)) == ["a", "[Work 2]", "d"])
        list.select(ids[2])
        #expect(Self.describe(list.sidebarLayout(for: list.tabs)) == ["a", "[Work 2]", "c", "d"])
    }

    @Test func foldersAreSaved() throws {
        var list = sample().0
        list.setFolder("Work", collapsed: true)
        list.createFolder(named: "Later")
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(list))
        #expect(decoded.folders == [TabFolder(name: "Work", isCollapsed: true), TabFolder(name: "Later")])
        #expect(decoded.tabs.map(\.folder) == list.tabs.map(\.folder))
    }

    @Test func collapsedFolderAtTheEndKeepsItsHeader() {
        var list = TabList(tabs: [Tab(title: "a"), Tab(title: "b", folder: "Work")])
        list.setFolder("Work", collapsed: true)
        let layout = list.sidebarLayout(for: list.tabs)
        #expect(layout.tabs.map(\.title) == ["a"])
        #expect(layout.trailing == [SidebarFolderHeader(folder: TabFolder(name: "Work", isCollapsed: true), tabCount: 1)])
    }

    /// Headers in brackets with their tab counts, then tab titles, top to bottom.
    private static func describe(_ layout: SidebarLayout) -> [String] {
        let header = { (h: SidebarFolderHeader) in "[\(h.folder.name) \(h.tabCount)]" }
        return layout.items.flatMap { $0.headers.map(header) + [$0.tab.title] } + layout.trailing.map(header)
    }
}
