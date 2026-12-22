import Foundation
import Testing
@testable import BrowserCore

/// Folders above the line: pinned tabs that keep their folder, as an import from Arc brings them.
@Suite struct PinnedFoldersTests {
    private func tab(_ name: String, folder: String? = nil, pinned: Bool = false) -> Tab {
        let url = URL(string: "https://\(name).example/")
        return Tab(url: url, title: name, folder: folder, pinnedURL: pinned ? url : nil)
    }

    /// Above the line: a, then Work with b and Docs with c. Below: d, then Reading with e.
    private func list() -> TabList {
        TabList(tabs: [
            tab("a", pinned: true), tab("b", folder: "Work", pinned: true), tab("c", folder: "Work / Docs", pinned: true),
            tab("d"), tab("e", folder: "Reading"),
        ])
    }

    private func id(_ name: String, in list: TabList) throws -> Tab.ID { try #require(list.tabs.first { $0.title == name }).id }

    private func above(_ list: TabList) -> [String] { Self.describe(list.pinnedLayout(for: list.pinnedTabs)) }
    private func below(_ list: TabList) -> [String] { Self.describe(list.sidebarLayout(for: list.tabs.filter { !$0.isPinned })) }

    private static func describe(_ layout: SidebarLayout) -> [String] {
        layout.rows.map { row in
            switch row {
            case .folder(let header): "[\(header.title) \(header.tabCount)]"
            case .tab(let tab, _, let depth): "\(tab.title) @\(depth)"
            }
        }
    }

    @Test func eachFolderShowsOnItsOwnSideOfTheLine() {
        let list = list()
        #expect(above(list) == ["a @0", "[Work 2]", "b @1", "[Docs 1]", "c @2"])
        #expect(below(list) == ["d @0", "[Reading 1]", "e @1"])
    }

    @Test func anEmptyFolderStaysWithTheFolderItsIn() {
        var list = list()
        list.createFolder(named: "Work / Later")
        list.createFolder(named: "New")
        #expect(above(list).contains("[Later 0]"))
        #expect(!below(list).contains("[Later 0]"))
        #expect(below(list).last == "[New 0]")
    }

    @Test func aCollapsedFolderHidesItsPinnedTabs() {
        var list = list()
        list.setFolder("Work", collapsed: true)
        #expect(above(list) == ["a @0", "[Work 2]"])
        #expect(list.pinnedTabs.count == 3)
    }

    @Test func everyRowAppearsOnce() {
        var list = list()
        list.setFolder("Reading", collapsed: true)
        list.createFolder(named: "Empty")
        let rows = list.sidebarLayout(for: list.tabs.filter { !$0.isPinned }).rows
        #expect(Set(rows.map(\.id)).count == rows.count)
        #expect(Self.describe(list.sidebarLayout(for: list.tabs.filter { !$0.isPinned })) == ["d @0", "[Reading 1]", "[Empty 0]"])
    }

    @Test func movingAPinnedTabKeepsItsFolderUnlessToldOtherwise() throws {
        var list = list()
        let b = try id("b", in: list)
        list.pin(b, at: 0)
        #expect(list.tab(b)?.folder == "Work")
        list.pin(b, folder: "")
        #expect(list.tab(b)?.folder == nil)
        list.pin(b, folder: "Work / Docs")
        #expect(list.tab(b)?.folder == "Work / Docs")
        #expect(list.tab(b)?.isPinned == true)
    }

    @Test func aRowDroppedAboveTheLineLandsWhereItWasLetGo() throws {
        var list = list()
        let a = try id("a", in: list)
        // Rows without it: b, c. Under b is inside Work, between b and c.
        let layout = list.pinnedLayout(for: list.pinnedTabs)
        #expect(list.folder(dropping: a, at: 1, in: layout) == "Work")
        let position = list.pinnedPosition(placing: a, at: 1, in: layout)
        #expect(position == 1)
        list.pin(a, at: position, folder: "Work")
        #expect(above(list) == ["[Work 3]", "b @1", "a @1", "[Docs 1]", "c @2"])
    }

    @Test func aTabFiledInAPinnedFolderIsPinnedAndTheOtherWayAround() throws {
        var list = list()
        let d = try id("d", in: list)
        list.moveTab(d, toFolder: "Work")
        #expect(list.tab(d)?.isPinned == true)
        #expect(above(list) == ["a @0", "[Work 3]", "b @1", "[Docs 1]", "c @2", "d @1"])
        list.moveTab(d, toFolder: "Reading")
        #expect(list.tab(d)?.isPinned == false)
        // Out of a folder, or into a new one, it stays on its side.
        let c = try id("c", in: list)
        list.moveTab(c, toFolder: nil)
        #expect(list.tab(c)?.isPinned == true)
        list.moveTab(c, toFolder: "Fresh")
        #expect(list.tab(c)?.isPinned == true)
        #expect(above(list).contains("[Fresh 1]"))
    }

    @Test func aFolderMovedIntoAPinnedOneIsPinnedToo() throws {
        var list = list()
        let moved = list.moveFolder("Reading", into: "Work")
        #expect(moved == "Work / Reading")
        let e = try id("e", in: list)
        #expect(list.tab(e)?.isPinned == true)
        #expect(below(list) == ["d @0"])
    }

    @Test func unpinningLeavesTheFolderAbove() throws {
        var list = list()
        let b = try id("b", in: list)
        list.unpin(b)
        #expect(list.tab(b)?.folder == nil)
        #expect(below(list) == ["b @0", "d @0", "[Reading 1]", "e @1"])
    }

    /// The whole trip: an import from Arc with folders and many tabs, then Clean Up and days without
    /// touching anything. Everything Arc kept pinned is still there, in its folder.
    @Test func cleanUpAndTheArchiveNeverTakeWhatArcKeptPinned() throws {
        func page(_ name: String, _ number: Int) throws -> ImportedPage {
            let folder: [String] = if name == "open" || number < 20 { [] } else if number < 60 { ["Folder \(number / 10)"] } else { ["Folder 2", "Inside"] }
            return ImportedPage(url: try #require(URL(string: "https://\(name)\(number).example/")), title: "\(name) \(number)", folder: folder)
        }
        let spaces = try (1...5).map { space in
            let pinned = try (1...80).map { try page("pinned", $0) }
            let open = try (1...60).map { try page("open", $0) }
            return ImportedSpace(name: "Space \(space)", pinned: pinned, open: open)
        }
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        for mapping in SpaceMapping.allCases {
            let plan = BrowserImport.plan(ImportedBrowser(source: .arc, spaces: spaces), spaces: mapping, now: now)
            #expect(plan.profiles.count == (mapping == .profiles ? 5 : 1))
            for profile in plan.profiles {
                var list = profile.tabs
                let kept = list.pinnedTabs
                #expect(kept.count == (mapping == .profiles ? 80 : 400))
                let archived = TabArchive.tabsToArchive(in: list, after: .twelveHours, now: now.addingTimeInterval(7 * 24 * 3600))
                #expect(Set(archived).isDisjoint(with: kept.map(\.id)))
                for id in TabList.cleanUpIDs(in: list.tabs) { list.close(id) }
                #expect(list.tabs.map(\.id) == kept.map(\.id))
                #expect(list.tabs.map(\.folder) == kept.map(\.folder))
            }
        }
    }
}
