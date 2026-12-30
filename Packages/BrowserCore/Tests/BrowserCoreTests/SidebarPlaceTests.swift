import Foundation
import Testing
@testable import BrowserCore

/// Dragging anywhere in the sidebar: favorites, pinned tabs, folders and the tabs below the line.
@Suite struct SidebarPlaceTests {
    private static func tab(_ name: String, folder: String? = nil, pinned: Bool = false) -> Tab {
        let url = URL(string: "https://\(name).example/")
        return Tab(url: url, title: name, folder: folder, pinnedURL: pinned ? url : nil)
    }

    /// Favorites f1, f2 (open, holds tab f2). Pinned: p1, Work with p2 and p3, p4. Below: a, b, Read with c, d.
    private static func content() -> SidebarContent {
        let held = tab("f2")
        let tabs = TabList(tabs: [
            tab("p1", pinned: true), tab("p2", folder: "Work", pinned: true), tab("p3", folder: "Work", pinned: true), tab("p4", pinned: true),
            held, tab("a"), tab("b"), tab("c", folder: "Read"), tab("d"),
        ])
        var library = ProfileLibrary()
        for name in ["f1", "f2"] {
            if let url = URL(string: "https://\(name).example/") { library.addFavorite(url: url, title: name, tab: name == "f2" ? held.id : nil) }
        }
        return SidebarContent(tabs: tabs, library: library)
    }

    private static func id(_ name: String, in content: SidebarContent) throws -> UUID {
        try #require(content.favorites.first { $0.title == name }?.id ?? content.tabs.tabs.first { $0.title == name }?.id)
    }

    /// `place` changes the content, which `#expect` can't call itself.
    private func expect(_ placed: Bool, _ expected: Bool) { #expect(placed == expected) }

    /// "f1 f2 | p1 [Work] p2 | a": the whole sidebar in one line.
    private static func describe(_ content: SidebarContent) -> String {
        let rows = { (section: SidebarSection) in
            content.layout(section).rows.map { row in
                switch row {
                case .folder(let header): "[\(header.folder.name)]"
                case .tab(let tab, _, let depth): String(repeating: ">", count: depth) + tab.title
                }
            }.joined(separator: " ")
        }
        return "\(content.favorites.map(\.title).joined(separator: " ")) | \(rows(.pinned)) | \(rows(.tabs))"
    }

    @Test func aTabGoesToAnExactPlaceInEveryGroup() throws {
        let start = Self.content()
        #expect(Self.describe(start) == "f1 f2 | p1 [Work] >p2 >p3 p4 | a b [Read] >c d")
        let b = try Self.id("b", in: start)

        var content = start
        expect(content.place(b, at: SidebarPlace(.pinned, before: try Self.id("p4", in: start))), true)
        #expect(Self.describe(content) == "f1 f2 | p1 [Work] >p2 >p3 b p4 | a [Read] >c d")
        #expect(content.tabs.tab(b)?.pinnedURL == URL(string: "https://b.example/"))

        content.place(b, at: SidebarPlace(.pinned, folder: "Work", before: try Self.id("p3", in: start)))
        #expect(Self.describe(content) == "f1 f2 | p1 [Work] >p2 >b >p3 p4 | a [Read] >c d")

        content.place(b, at: SidebarPlace(.favorites, before: try Self.id("f2", in: start)))
        #expect(Self.describe(content) == "f1 b f2 | p1 [Work] >p2 >p3 p4 | a [Read] >c d")
        #expect(content.tabs.tab(b)?.isPinned == false)

        // Out of the favorites by the tab's id or the favorite's.
        content.place(try Self.id("b", in: content), at: SidebarPlace(.tabs, before: try Self.id("d", in: start)))
        #expect(Self.describe(content) == "f1 f2 | p1 [Work] >p2 >p3 p4 | a [Read] >c b d")
        #expect(content.tabs.tab(b) != nil)
    }

    @Test func aPinnedTabLandsWhereItsDroppedBelowTheLine() throws {
        var content = Self.content()
        content.place(try Self.id("p2", in: content), at: SidebarPlace(.tabs, folder: "Read"))
        #expect(Self.describe(content) == "f1 f2 | p1 [Work] >p3 p4 | a b [Read] >c >p2 d")
        content.place(try Self.id("p1", in: content), at: SidebarPlace(.tabs))
        #expect(Self.describe(content) == "f1 f2 | [Work] >p3 p4 | a b [Read] >c >p2 d p1")
    }

    @Test func aFavoriteWithNoOpenTabBecomesASleepingOne() throws {
        var content = Self.content()
        let favorite = try Self.id("f1", in: content)
        let selected = content.tabs.selectedID
        expect(content.place(favorite, at: SidebarPlace(.pinned, before: try Self.id("p1", in: content))), true)
        #expect(Self.describe(content) == "f2 | f1 p1 [Work] >p2 >p3 p4 | a b [Read] >c d")
        #expect(content.tabs.selectedID == selected)
        #expect(content.tabs.tab(SidebarContent.tabID(for: favorite))?.url == URL(string: "https://f1.example/"))
    }

    @Test func aFavoritesTabIsPinnedOnThePageTheFavoriteKept() throws {
        var content = Self.content()
        let held = try #require(content.favorites.last?.tabID)
        content.tabs.update(held) { $0.url = URL(string: "https://f2.example/deep/page") }
        content.place(held, at: SidebarPlace(.pinned))
        #expect(content.tabs.tab(held)?.pinnedURL == URL(string: "https://f2.example/"))
        #expect(content.tabs.tab(held)?.url == URL(string: "https://f2.example/deep/page"))
    }

    @Test func refusesWhatCantGoThere() throws {
        var content = Self.content()
        let blank = Tab()
        content.tabs.append(blank)
        let copy = Self.tab("f1")
        content.tabs.append(copy)
        let before = content
        expect(content.place(blank.id, at: SidebarPlace(.favorites)), false)
        expect(content.place(blank.id, at: SidebarPlace(.pinned)), false)
        expect(content.place(copy.id, at: SidebarPlace(.favorites)), false)
        expect(content.place(UUID(), at: SidebarPlace(.tabs)), false)
        #expect(content == before)
    }

    @Test func aSecondDropWithTheSamePlaceChangesNothing() throws {
        // The sidebar shows the drop before the command runs; when it has run, the two must agree.
        for name in ["a", "p2", "f1", "f2"] {
            let start = Self.content()
            let id = try Self.id(name, in: start)
            for place in [SidebarPlace(.favorites), SidebarPlace(.pinned, folder: "Work"), SidebarPlace(.tabs, before: try Self.id("d", in: start))] {
                var once = start
                once.place(id, at: place)
                let shown = once.showing(.place(place), of: id)
                #expect(Self.describe(shown) == Self.describe(once), "\(name) to \(place)")
            }
        }
    }

    // MARK: Places

    private static func layouts() -> [SidebarContent] {
        var nested = TabList(tabs: [
            tab("p1", folder: "One", pinned: true), tab("p2", folder: "One / In", pinned: true), tab("p3", folder: "Two", pinned: true),
            tab("a", folder: "Big"), tab("b"), tab("c", folder: "Big / Mid"), tab("d", folder: "Big / Mid / Low"), tab("e", folder: "Shut"), tab("f"),
        ])
        nested.setFolder("Shut", collapsed: true)
        nested.createFolder(named: "Empty")
        nested.createFolder(named: "Big / Empty")
        // The selected tab shows under its collapsed folder.
        var selected = nested
        if let e = nested.tabs.first(where: { $0.title == "e" }) { selected.select(e.id) }
        let single = TabList(tabs: [tab("only")])
        return [content()] + [nested, selected, single].map { SidebarContent(tabs: $0, library: ProfileLibrary()) }
    }

    /// Every place shows the row in the very gap its anchor stands for, and moves nothing else.
    @Test func everySlotShowsTheRowWhereItWillLand() throws {
        for content in Self.layouts() {
            for id in content.tabs.tabs.map(\.id) + content.favorites.map(\.id) {
                let rest = content.removing(id)
                for section in [SidebarSection.pinned, .tabs] {
                    let slots = rest.slots(in: section)
                    #expect(slots.map(\.anchor) == slots.map(\.anchor).sorted(), "places go top to bottom")
                    for slot in slots where !slot.isIntoFolder {
                        var moved = content
                        expect(moved.place(id, at: slot.place), true)
                        let shown = moved.listed.map(\.id).filter { !content.listed.map(\.id).contains($0) }.first ?? id
                        let tab = moved.favorite(id)?.tabID ?? shown
                        let row = try #require(SidebarGeometry.row(of: tab, in: moved.layout(section).rows))
                        #expect(row.depth == slot.place.folder.map { TabFolder.ancestors(of: $0).count + 1 } ?? 0)
                        // Filing something in an empty folder brings that folder above the other empty ones.
                        let wasEmpty = slot.place.folder.map { name in !rest.listed.contains { $0.isPinned == (section == .pinned) && $0.folder.map { TabFolder.isInside($0, name) } == true } } ?? false
                        guard !wasEmpty else { continue }
                        #expect(abs(slot.anchor - (row.top + 16)) <= 34, "\(slot) shows at \(row.top) in \(Self.describe(moved))")
                        let others = moved.layout(section).rows.filter { $0.id != .tab(tab) }.map(\.id)
                        #expect(others == rest.layout(section).rows.map(\.id), "\(slot) moved something else: \(Self.describe(moved))")
                    }
                }
            }
        }
    }

    @Test func underAFoldersLastTabComesTheFolderThenOutOfIt() throws {
        let content = Self.content()
        let rest = content.removing(try Self.id("a", in: content))
        // b, [Read], c, d
        let under = rest.slots(in: .tabs).filter { $0.anchor >= 2 * 34 + 30 && $0.anchor < 3 * 34 + 30 }
        #expect(under.map(\.place.folder) == ["Read", nil])
        #expect(under.last?.place.before == (try Self.id("d", in: content)))
    }

    @Test func aCollapsedFolderTakesDropsOnItsHeaderOnly() throws {
        var content = Self.content()
        content.tabs.setFolder("Read", collapsed: true)
        let rest = content.removing(try Self.id("a", in: content))
        let slots = rest.slots(in: .tabs)
        #expect(slots.filter { $0.place.folder == "Read" }.map(\.isIntoFolder) == [true])
        #expect(slots.count == 5) // above b, above Read, in Read, above d, last
    }

    // MARK: The pointer

    private static func geometry(_ content: SidebarContent) -> SidebarGeometry {
        SidebarGeometry(x: 8, top: 80, width: 224, favoritesHeight: content.favorites.isEmpty ? SidebarMetrics.hintHeight : SidebarMetrics.gridHeight(content.favorites.count),
                        pinnedHeight: SidebarMetrics.height(of: content.layout(.pinned).rows), listHeight: 600)
    }

    private static func settle(_ map: SidebarDragMap, _ content: SidebarContent, x: Double, y: Double, from landing: SidebarLanding) -> SidebarLanding {
        map.landing(x: x, y: y, rowY: y, from: landing) { geometry(content.showing($0, of: map.id)) }
    }

    /// Making room for the tab moves the groups under a still pointer. The place must not change
    /// because of it, or the sidebar would flicker.
    @Test func aStillPointerKeepsItsPlace() throws {
        for content in Self.layouts() {
            for id in content.tabs.tabs.map(\.id) + content.favorites.map(\.id) {
                let map = try #require(SidebarDragMap(dragging: id, in: content))
                for direction in [Array(stride(from: 60.0, to: 900, by: 7)), Array(stride(from: 900.0, to: 60, by: -7))] {
                    var landing = SidebarLanding.home
                    for y in direction {
                        for x in [30.0, 200] {
                            landing = Self.settle(map, content, x: x, y: y, from: landing)
                            #expect(Self.settle(map, content, x: x, y: y, from: landing) == landing, "at \(x), \(y) in \(Self.describe(content))")
                        }
                    }
                }
            }
        }
    }

    /// Picked up and not moved, or brought back, a row stays where it is.
    @Test func aRowLandsBackWhereItStarted() throws {
        for content in Self.layouts() {
            for id in content.listed.map(\.id) + content.favorites.map(\.id) {
                let map = try #require(SidebarDragMap(dragging: id, in: content))
                let geometry = Self.geometry(content)
                guard let frame = geometry.frame(of: id, in: content) else { continue }
                let landing = map.landing(x: frame.midX, y: frame.midY, rowY: frame.midY, in: geometry)
                #expect(Self.describe(content.showing(landing, of: id)) == Self.describe(content) || landing.place?.folder.map { content.tabs.isHidden($0) } == true, "\(landing) for \(frame) in \(Self.describe(content))")
            }
        }
    }

    @Test func everyGroupIsReachableFromEveryOther() throws {
        let content = Self.content()
        for name in ["f1", "f2", "p1", "p2", "a", "c"] {
            let id = try Self.id(name, in: content)
            let map = try #require(SidebarDragMap(dragging: id, in: content))
            var landing = SidebarLanding.home
            var seen: [SidebarPlace] = []
            for y in stride(from: 80.0, to: 700, by: 2) {
                landing = Self.settle(map, content, x: 100, y: y, from: landing)
                if let place = landing.place, !seen.contains(place) { seen.append(place) }
            }
            #expect(Set(seen.map(\.section)) == Set(SidebarSection.allCases), "\(name): \(seen)")
            // One place between any two rows of the other groups, at least.
            #expect(seen.filter { $0.section == .tabs }.count >= content.layout(.tabs).tabs.count, "\(name)")
            #expect(seen.filter { $0.section == .pinned }.count >= content.layout(.pinned).tabs.count, "\(name)")
        }
    }

    @Test func aPlaceTheTabCantTakeFallsToTheNextGroup() throws {
        var content = Self.content()
        let copy = Self.tab("f1")
        content.tabs.append(copy)
        let geometry = Self.geometry(content)
        let map = try #require(SidebarDragMap(dragging: copy.id, in: content))
        #expect(map.landing(x: 40, y: 90, rowY: 90, in: geometry).place == SidebarPlace(.pinned, before: try Self.id("p1", in: content)))
        let blank = Tab()
        content.tabs.append(blank)
        let empty = try #require(SidebarDragMap(dragging: blank.id, in: content))
        #expect(empty.landing(x: 40, y: 90, rowY: 90, in: geometry).place?.section == .tabs)
    }

    @Test func scrolledRowsTakeTheDropUnderThePointer() throws {
        let tabs = (0..<60).map { Self.tab("t\($0)") }
        let content = SidebarContent(tabs: TabList(tabs: tabs), library: ProfileLibrary())
        let map = try #require(SidebarDragMap(dragging: tabs[0].id, in: content))
        var geometry = Self.geometry(content)
        geometry.listHeight = 200
        geometry.listOffset = 34 * 20
        let first = geometry.listTop + 16
        #expect(map.landing(x: 40, y: first, rowY: first, in: geometry).place?.before == tabs[21].id)
        // Past the end of what shows, the last place on screen, never one out of sight.
        #expect(map.landing(x: 40, y: 5000, rowY: 5000, in: geometry).place?.before == tabs[26].id)
    }

    @Test func tilesMirrorInRightToLeftLanguages() {
        var geometry = SidebarGeometry(x: 8, top: 0, width: 224, favoritesHeight: 44, pinnedHeight: 0, listHeight: 100)
        #expect(geometry.tile(0).x == 8 && geometry.tile(4).y == 52)
        geometry.isRightToLeft = true
        #expect(geometry.tile(3).x == 8)
    }
}
