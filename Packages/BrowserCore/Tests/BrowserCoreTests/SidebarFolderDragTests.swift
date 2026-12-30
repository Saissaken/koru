import Foundation
import Testing
@testable import BrowserCore

/// Dragging whole folders, folders with nothing in them, and the sidebar as icons.
@Suite struct SidebarFolderDragTests {
    private typealias Base = SidebarPlaceTests

    private func expect(_ placed: Bool, _ expected: Bool) { #expect(placed == expected) }

    /// Base's layouts, and empty folders in the middle of both lists.
    private static func layouts() throws -> [SidebarContent] {
        var spread = Base.content()
        spread.tabs.createFolder(named: "Bare")
        spread.tabs.createFolder(named: "Top")
        spread.tabs.createFolder(named: "Read / Bare")
        spread.place(folder: "Bare", at: SidebarPlace(.tabs, before: try Base.id("b", in: spread)))
        spread.place(folder: "Top", at: SidebarPlace(.pinned, beforeFolder: "Work"))
        spread.place(folder: "Read / Bare", at: SidebarPlace(.tabs, folder: "Read", before: try Base.id("c", in: spread)))
        return Base.layouts() + [spread]
    }

    @Test func aFolderGoesToAnExactPlaceWithEverythingInIt() throws {
        var content = Base.content()
        expect(content.place(folder: "Work", at: SidebarPlace(.tabs, before: try Base.id("b", in: content))), true)
        #expect(Base.describe(content) == "f1 f2 | p1 p4 | a [Work] >p2 >p3 b [Read] >c d")
        #expect(content.tabs.tabs.first { $0.title == "p2" }?.isPinned == false)

        content.place(folder: "Work", at: SidebarPlace(.tabs, folder: "Read", before: try Base.id("c", in: content)))
        #expect(Base.describe(content) == "f1 f2 | p1 p4 | a b [Read] [Read / Work] >>p2 >>p3 >c d")

        content.place(folder: "Read", at: SidebarPlace(.pinned, before: try Base.id("p4", in: content)))
        #expect(Base.describe(content) == "f1 f2 | p1 [Read] [Read / Work] >>p2 >>p3 >c p4 | a b d")
        #expect(content.tabs.tabs.first { $0.title == "c" }?.pinnedURL == URL(string: "https://c.example/"))

        content.place(folder: "Read / Work", at: SidebarPlace(.pinned))
        #expect(Base.describe(content) == "f1 f2 | p1 [Read] >c p4 [Work] >p2 >p3 | a b d")
    }

    @Test func refusesWhatAFolderCantDo() throws {
        var content = Base.content()
        content.tabs.createFolder(named: "Read / Work")
        content.tabs.createFolder(named: "Blank")
        let blank = Tab(folder: "Blank")
        content.tabs.append(blank)
        let before = content
        expect(content.place(folder: "Work", at: SidebarPlace(.favorites)), false)
        expect(content.place(folder: "Work", at: SidebarPlace(.tabs, folder: "Read")), false)
        expect(content.place(folder: "Read", at: SidebarPlace(.tabs, folder: "Read / Work")), false)
        expect(content.place(folder: "Blank", at: SidebarPlace(.pinned)), false)
        expect(content.place(folder: "None", at: SidebarPlace(.tabs)), false)
        #expect(content == before)
    }

    @Test func anEmptyFolderKeepsTheExactPlaceItWasGiven() throws {
        var content = Base.content()
        content.tabs.createFolder(named: "Bare")
        #expect(Base.describe(content).hasSuffix("| a b [Read] >c d [Bare]"))
        content.place(folder: "Bare", at: SidebarPlace(.pinned, before: try Base.id("p4", in: content)))
        #expect(Base.describe(content) == "f1 f2 | p1 [Work] >p2 >p3 [Bare] p4 | a b [Read] >c d")
        // Saved with the tabs.
        content.tabs = try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(content.tabs))
        #expect(Base.describe(content) == "f1 f2 | p1 [Work] >p2 >p3 [Bare] p4 | a b [Read] >c d")
        // Its first tab goes in without moving it, and taking that out leaves it there.
        let a = try Base.id("a", in: content)
        content.place(a, at: SidebarPlace(.pinned, folder: "Bare"))
        #expect(Base.describe(content) == "f1 f2 | p1 [Work] >p2 >p3 [Bare] >a p4 | b [Read] >c d")
        content.place(a, at: SidebarPlace(.favorites))
        #expect(Base.describe(content) == "f1 f2 a | p1 [Work] >p2 >p3 [Bare] p4 | b [Read] >c d")
    }

    @Test func anEmptyFolderStaysWhenTheTabBelowItCloses() throws {
        var content = Base.content()
        content.tabs.createFolder(named: "Bare")
        let a = try Base.id("a", in: content)
        content.place(folder: "Bare", at: SidebarPlace(.tabs, before: a))
        content.tabs.close(a)
        #expect(Base.describe(content).hasSuffix("| [Bare] b [Read] >c d"))
    }

    @Test func aFolderFiledFromTheMenuJoinsAnEmptyPinnedOneAboveTheLine() throws {
        var content = Base.content()
        content.tabs.createFolder(named: "Bare")
        content.place(folder: "Bare", at: SidebarPlace(.pinned))
        content.tabs.moveTab(try Base.id("a", in: content), toFolder: "Bare")
        #expect(content.tabs.tabs.first { $0.title == "a" }?.isPinned == true)
    }

    @Test func everySlotShowsTheHeaderWhereItWillLand() throws {
        for content in try Self.layouts() {
            for name in content.tabs.allFolders.map(\.name) {
                let rest = content.removing(.folder(name))
                for section in [SidebarSection.pinned, .tabs] {
                    for slot in rest.slots(in: section) where !slot.isIntoFolder && content.accepts(folder: name, at: slot.place) {
                        let moved = content.showing(.place(slot.place), of: .folder(name))
                        let new = slot.place.name(of: name)
                        let rows = moved.layout(section).rows
                        let row = try #require(SidebarGeometry.header(new, in: rows))
                        #expect(abs(slot.anchor - (row.top + 16)) <= 34, "\(name) to \(slot) shows at \(row.top) in \(Base.describe(moved))")
                        #expect(rows.filter { $0.id != .folder(new) }.map(\.id) == rest.layout(section).rows.map(\.id), "\(name) to \(slot): \(Base.describe(moved))")
                    }
                }
            }
        }
    }

    /// The command does what the drag showed, and nothing is lost on the way.
    @Test func theDropIsWhatWasShown() throws {
        for content in try Self.layouts() {
            for name in content.tabs.allFolders.map(\.name) {
                let map = try #require(SidebarDragMap(dragging: .folder(name), in: content))
                var landing = SidebarLanding.home
                for y in stride(from: 60.0, to: 900, by: 9) {
                    landing = Base.settle(map, content, x: 100, y: y, from: landing)
                    #expect(Base.settle(map, content, x: 100, y: y, from: landing) == landing, "\(name) at \(y) in \(Base.describe(content))")
                    guard let place = landing.place else { continue }
                    var dropped = content
                    expect(dropped.place(folder: name, at: place), true)
                    #expect(Set(dropped.tabs.tabs.map(\.id)) == Set(content.tabs.tabs.map(\.id)))
                    #expect(dropped.tabs.allFolders.count == content.tabs.allFolders.count)
                    guard case .place = landing else { continue }
                    let shown = content.showing(landing, of: .folder(name))
                    #expect(shown == dropped.showing(.home, of: .folder(place.name(of: name))))
                }
            }
        }
    }

    @Test func aFolderLandsBackWhereItStarted() throws {
        for content in try Self.layouts() {
            for name in content.tabs.allFolders.map(\.name) {
                let map = try #require(SidebarDragMap(dragging: .folder(name), in: content))
                let shown = content.showing(.home, of: .folder(name))
                guard let frame = Base.geometry(shown).frame(of: .folder(name), in: shown) else { continue }
                #expect(map.landing(x: 100, y: frame.midY, rowY: frame.midY, in: Base.geometry(shown)) == .home, "\(name) in \(Base.describe(content))")
            }
        }
    }

    // MARK: As icons

    @Test func everyIconPlaceShowsTheIconThere() throws {
        for content in try Self.layouts() + [SidebarContent(tabs: TabList(tabs: [Base.tab("a"), Base.tab("b")]), library: ProfileLibrary())] {
            for id in content.listed.map(\.id) + content.favorites.map(\.id) {
                let slots = SidebarIconColumn(content.removing(id)).slots
                #expect(slots.map(\.anchor) == slots.map(\.anchor).sorted())
                #expect(Set(slots.map(\.place.section)) == Set(SidebarSection.allCases))
                let rest = SidebarIconColumn(content.removing(id))
                for slot in slots {
                    var moved = content
                    expect(moved.place(id, at: slot.place), true)
                    let column = SidebarIconColumn(moved)
                    let own = Set([id, SidebarContent.favoriteID(for: id), SidebarContent.tabID(for: id)] + [content.favorite(id)?.tabID].compactMap { $0 })
                    let shown = try #require(column.ids(slot.place.section).first(where: own.contains))
                    let top = try #require(column.top(of: shown, in: moved))
                    #expect(abs(top + 17 - slot.anchor) <= 24, "\(slot) shows at \(top)")
                    for section in SidebarSection.allCases {
                        #expect(column.ids(section).filter { !own.contains($0) } == rest.ids(section), "\(slot) moved something else")
                    }
                }
                let map = try #require(SidebarIconMap(dragging: id, in: content))
                let top = try #require(SidebarIconColumn(content).top(of: id, in: content))
                #expect(map.landing(y: top + 17, shown: 0...2000) == .home)
            }
        }
    }

    @Test func betweenTwoTabsOfAFolderIsInThatFolder() throws {
        let content = Base.content()
        let places = SidebarIconColumn(content.removing(try Base.id("a", in: content))).slots.map(\.place)
        #expect(places.first { $0.before == (try? Base.id("p3", in: content)) }?.folder == "Work")
        #expect(places.first { $0.before == (try? Base.id("p2", in: content)) }?.folder == nil)
    }

    @Test func aPrivateWindowsIconsNeverBecomeFavorites() throws {
        let content = Base.content()
        let map = try #require(SidebarIconMap(dragging: try Base.id("a", in: content), in: content, allowsFavorites: false))
        #expect(map.landing(y: 0, shown: 0...500).place?.section == .pinned)
    }
}
