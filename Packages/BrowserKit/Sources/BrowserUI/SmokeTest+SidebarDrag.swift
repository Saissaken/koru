#if DEBUG
import AppKit
import BrowserCore
import SwiftUI

/// Drags in the real window, with the mouse's own events: every group of the sidebar to every
/// other, whole folders, and the sidebar as icons. The slot must be under the pointer, stay still while the pointer does, and be exactly
/// where the tab ends up.
extension SmokeTest {
    static func checkSidebarDrag(model: BrowserModel) async throws {
        let start = model.activeProfile.id
        let profile = addDragProfile(to: model)
        guard let mouse = SidebarMouse(model: model) else { return try expect(false, "a sidebar to drag in") }
        // As tall as the screen allows, so most rows show without scrolling.
        let frame = mouse.window.frame
        if let screen = mouse.window.screen?.visibleFrame {
            mouse.window.setFrame(CGRect(x: frame.minX, y: screen.minY, width: frame.width, height: screen.height), display: true)
        }
        defer { mouse.window.setFrame(frame, display: true) }
        try await mouse.settle()
        try checkPlaces(mouse, "at rest")

        // Each name, and the row or tile it's dropped on. "Bare" is an empty folder.
        let drags = [
            ("Open 2", "Pinned 2"), ("Open 3", "Filed 1"), ("Open 4", "Fav 2"), ("Pinned 1", "Open 5"), ("Pinned 3", "Fav 1"),
            ("Fav 3", "Pinned 2"), ("Fav 2", "Open 5"), ("Filed 2", "Open 1"), ("Open 5", "Open 1"), ("Fav 1", "Open 4"),
            ("Work", "Open 1"), ("Bare", "Pinned 2"), ("Work", "Pinned 2"), ("Bare", "Open 6"), ("Open 6", "Bare"),
        ]
        var failures = try await run(drags, mouse, model)
        try await checkEscape(mouse, model)

        model.settings.sidebarShowsIcons = true
        try await mouse.settle()
        try await mouse.settle()
        try checkPlaces(mouse, "as icons, at rest")
        let icons = [("Open 1", "Pinned 2"), ("Pinned 2", "Fav 4"), ("Fav 4", "Open 5"), ("Open 5", "Open 1")]
        failures += try await run(icons, mouse, model)
        model.settings.sidebarShowsIcons = false
        try await mouse.settle()
        model.switchProfile(to: start)
        await model.deleteProfile(profile)
        try await checkLongList(mouse, model)
        model.switchProfile(to: start)
        try expect(failures.isEmpty, "all \(drags.count + icons.count) drags work, \(failures.count) failed")
    }

    /// Tabs and folders in a list much longer than the sidebar: the rows never built, far above the
    /// ones in sight, must take the height the drag counts for them.
    private static func checkLongList(_ mouse: SidebarMouse, _ model: BrowserModel) async throws {
        let tabs = (1...120).map { number in
            Tab(url: URL(string: "https://long-\(number).example.com/"), title: "Long \(number)", folder: number.isMultiple(of: 4) ? "Folder \(number)" : nil)
        }
        let profile = Profile(name: "Long", symbol: Profile.symbols[0])
        model.profileStore.add(profile, tabs: TabList(tabs: tabs), library: ProfileLibrary())
        model.switchProfile(to: profile.id)
        try await mouse.settle()
        var off: [String] = []
        // To the end at once, so what's between is never built, then back up in jumps.
        for part in [1, 0.6, 0.3, 0.9, 0.1, 0] {
            mouse.scrollTabs(to: part)
            try await mouse.settle()
            say("  long list at \(part): \(mouse.misplaced().prefix(3)) \(mouse.listHeights())")
            off += mouse.misplaced()
        }
        await model.deleteProfile(profile.id)
        try expect(off.isEmpty, "a long list with folders, scrolled: every row is where the drag expects it \(off.prefix(3))")
    }

    /// Runs every drag, even after a failure: they tell more together. What failed.
    private static func run(_ drags: [(String, String)], _ mouse: SidebarMouse, _ model: BrowserModel) async throws -> [String] {
        var failures: [String] = []
        for (name, target) in drags {
            do {
                try await check(name, onto: target, mouse, model)
            } catch let failure as Failure {
                failures.append(failure.description)
                mouse.escape()
                if let point = mouse.middle(of: name) { try await mouse.release(at: point) }
                try await mouse.settle()
                try await mouse.settle()
            }
        }
        return failures
    }

    private static func check(_ name: String, onto target: String, _ mouse: SidebarMouse, _ model: BrowserModel) async throws {
        let what = "\(name) dragged onto \(target)"
        for row in [target, name] {
            mouse.reveal(row)
            try await mouse.settle()
        }
        guard let from = mouse.middle(of: name), let to = mouse.middle(of: target) else { return try expect(false, "\(what): both are in the sidebar") }
        try await mouse.press(at: from)
        try await mouse.move(from: from, to: to)
        try expect(mouse.drag.item != nil, "\(what): the drag started (\(mouse.explain(from)))")
        try await mouse.settle()
        let landing = mouse.drag.landing
        // The pointer is still: moved by nothing, the place must not change.
        try await mouse.move(from: to, to: to)
        try expect(mouse.drag.landing == landing, "\(what): a still pointer keeps its place")
        try checkPlaces(mouse, what)
        let shown = mouse.describe(holding: name)
        guard let slot = mouse.slot() else { return try expect(false, "\(what): shows a slot (\(landing))") }
        try expect((abs(slot.midY - to.y) <= 24 || slot.midY < to.y && mouse.isLast(slot)) && slot.minX - 8 <= to.x && to.x <= slot.maxX + 8, "\(what): the slot \(slot) is under the pointer \(to)")
        try await mouse.release(at: to)
        try await waitUntil("\(what): the card settles", timeout: .seconds(3)) { mouse.drag.item == nil }
        let landed = mouse.describe(holding: name)
        try expect(landed == shown, "\(what): lands where the slot was (\(shown) → \(landed))")
    }

    /// Where the rows and tiles really are matches where the drag thinks they are.
    private static func checkPlaces(_ mouse: SidebarMouse, _ when: String) throws {
        let off = mouse.misplaced()
        try expect(off.isEmpty, "\(when): every row and tile is where the drag expects it \(off)\(off.isEmpty ? "" : mouse.listHeights())")
    }

    private static func checkEscape(_ mouse: SidebarMouse, _ model: BrowserModel) async throws {
        let before = mouse.describe()
        // The list is longer than the sidebar: two rows that fit in it together, both in sight.
        for row in ["Fav 2", "Open 1"] {
            mouse.reveal(row)
            try await mouse.settle()
        }
        guard let from = mouse.middle(of: "Open 1"), let to = mouse.middle(of: "Fav 2") else { return try expect(false, "rows for Escape") }
        try await mouse.press(at: from)
        try await mouse.move(from: from, to: to)
        mouse.escape()
        try await mouse.move(from: to, to: CGPoint(x: to.x, y: to.y + 20))
        try await mouse.release(at: to)
        try await waitUntil("Escape ends the drag", timeout: .seconds(3)) { mouse.drag.item == nil }
        try expect(mouse.describe() == before, "Escape puts the tab back (\(before) → \(mouse.describe()))")
    }

    /// A profile with something in every group: favorites, pinned tabs, a folder and open tabs.
    static func addDragProfile(to model: BrowserModel) -> Profile.ID {
        func tab(_ name: String, folder: String? = nil, pinned: Bool = false) -> Tab {
            let url = URL(string: "https://\(name.lowercased().replacingOccurrences(of: " ", with: "-")).example.com/")
            return Tab(url: url, title: name, folder: folder, pinnedURL: pinned ? url : nil)
        }
        var tabs = TabList(tabs: [
            tab("Pinned 1", pinned: true), tab("Pinned 2", pinned: true), tab("Filed 1", folder: "Work", pinned: true),
            tab("Filed 2", folder: "Work", pinned: true), tab("Pinned 3", pinned: true),
        ] + (1...6).map { tab("Open \($0)") })
        tabs.createFolder(named: "Bare")
        let favorites = (1...4).compactMap { number in
            URL(string: "https://fav-\(number).example.com/").map { Favorite(url: $0, title: "Fav \(number)") }
        }
        let profile = Profile(name: "Drag", symbol: Profile.symbols[0])
        model.profileStore.add(profile, tabs: tabs, library: ProfileLibrary(favorites: favorites))
        model.switchProfile(to: profile.id)
        return profile.id
    }
}

/// The mouse over the front window's sidebar, sent as the events a real one makes.
@MainActor
struct SidebarMouse {
    let model: BrowserModel
    let window: NSWindow
    let view: NSView
    let drag: SidebarDrag

    init?(model: BrowserModel) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView is BrowserLayoutView }),
              let layout = window.contentView as? BrowserLayoutView, let view = layout.chrome.sidebarDrag.sidebarView else { return nil }
        self.model = model
        self.window = window
        self.view = view
        drag = layout.chrome.sidebarDrag
    }

    private var content: SidebarContent { drag.showing(SidebarContent(tabs: model.session.tabs, library: model.session.library)) }

    /// Every name the sidebar shows, group by group, folders included. `held`, if it's a folder, is
    /// only its header, as while it's dragged.
    func describe(holding held: String? = nil) -> String {
        var content = content
        if let folder = held.flatMap(item), case .folder = folder { content = content.showing(.home, of: folder) }
        let rows = { (section: SidebarSection) in
            content.layout(section).rows.map { row in
                switch row {
                case .folder(let header): "[\(header.folder.name)]"
                case .tab(let tab, _, let depth): String(repeating: ">", count: depth) + tab.title
                }
            }.joined(separator: ", ")
        }
        return "\(content.favorites.map(\.title).joined(separator: ", ")) | \(rows(.pinned)) | \(rows(.tabs))"
    }

    func middle(of name: String) -> CGPoint? {
        item(name).flatMap(frame).map { CGPoint(x: $0.midX, y: $0.midY) }
    }

    /// A favorite, a tab or a folder by its name. A folder inside another goes by its last level.
    private func item(_ name: String) -> SidebarMovable? {
        if let id = content.favorites.first(where: { $0.title == name })?.id ?? content.listed.first(where: { $0.title == name })?.id { return .tab(id) }
        return content.tabs.allFolders.first { TabFolder.leaf(of: $0.name) == name }.map { .folder($0.name) }
    }

    /// Scrolls the row into view when its list is longer than its share.
    func reveal(_ name: String) {
        guard let item = item(name), let frame = drag.expectedFrame?(item, content),
              let rows = isPinned(item) && !model.settings.sidebarShowsIcons ? drag.pinnedRows : drag.tabRows else { return }
        // Clear of the fade at the list's end, and of the edges that scroll it.
        rows.scrollToVisible(rows.convert(CGRect(x: frame.x, y: frame.y - 30, width: frame.width, height: frame.height + 60), from: view))
    }

    /// Where it's really drawn, once the views leaving are gone.
    private func frame(_ item: SidebarMovable) -> CGRect? {
        guard let frames = drag.measured[item]?.values, let expected = drag.expectedFrame?(item, content) else { return nil }
        return frames.min { abs($0.minY - expected.y) < abs($1.minY - expected.y) }
    }

    private func isInSight(_ frame: SidebarRect, _ item: SidebarMovable) -> Bool {
        if case .tab(let id) = item, content.favorite(id) != nil, !model.settings.sidebarShowsIcons { return true }
        let rows = isPinned(item) && !model.settings.sidebarShowsIcons ? drag.pinnedRows : drag.tabRows
        guard let clip = rows?.enclosingScrollView?.contentView else { return false }
        let shown = view.convert(clip.bounds, from: clip)
        return frame.y >= shown.minY && frame.y + frame.height <= shown.maxY
    }

    /// Nothing is below it: a pointer past the end of the list is held there too.
    func isLast(_ slot: CGRect) -> Bool {
        !shown.compactMap { frame($0.item) }.contains { $0.minY > slot.minY + 1 }
    }

    private func isPinned(_ item: SidebarMovable) -> Bool {
        content.layout(.pinned).rows.contains { row in
            switch (row, item) {
            case (.tab(let tab, _, _), .tab(let id)): tab.id == id
            case (.folder(let header), .folder(let name)): header.folder.name == name
            default: false
            }
        }
    }

    /// Everything drawn now, with its title.
    private var shown: [(item: SidebarMovable, title: String)] {
        let favorites = content.favorites.map { (item: SidebarMovable.tab($0.id), title: $0.title) }
        guard !model.settings.sidebarShowsIcons else {
            return favorites + content.listed.map { (.tab($0.id), $0.title) }
        }
        return favorites + (content.layout(.pinned).rows + content.layout(.tabs).rows).map { row in
            switch row {
            case .tab(let tab, _, _): (.tab(tab.id), tab.title)
            case .folder(let header): (.folder(header.folder.name), header.title)
            }
        }
    }

    /// Jumps to a part of the list below the line: 0 is its top and 1 its end.
    func scrollTabs(to part: Double) {
        guard let scroll = drag.tabRows?.enclosingScrollView, let document = scroll.documentView else { return }
        let end = max(0, document.frame.height + scroll.contentInsets.bottom - scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: end * part))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    /// How tall the list's rows are drawn, and how tall the drag counts them.
    func listHeights() -> String {
        " scrolled \(SidebarDrag.scrollOffset(of: drag.tabRows)), rows \(drag.tabRows?.bounds.height ?? 0), counted \(SidebarMetrics.height(of: content.layout(.tabs).rows))"
    }

    /// The empty slot, where it's really drawn.
    func slot() -> CGRect? {
        shown.first { drag.isSlot($0.item) }.flatMap { frame($0.item) }
    }

    /// Rows and tiles drawn more than a point away from their worked out place.
    func misplaced() -> [String] {
        let content = content
        return shown.compactMap { item, title in
            guard let frame = drag.expectedFrame?(item, content) else { return "\(title) has no place" }
            // Rows scrolled out of sight aren't built.
            guard isInSight(frame, item) else { return nil }
            guard let real = self.frame(item) else { return "\(title) isn't drawn" }
            let isThere = abs(frame.x - real.minX) <= 1 && abs(frame.y - real.minY) <= 1 && abs(frame.width - real.width) <= 1
            return isThere ? nil : "\(title) at \(real), expected \(frame)"
        }
    }

    /// Why a press may have started nothing.
    func explain(_ point: CGPoint) -> String {
        let place = view.convert(point, to: nil)
        var hit = window.contentView?.superview?.hitTest(place)
        var chain: [String] = []
        while let view = hit, chain.count < 6 {
            chain.append("\(type(of: view))")
            hit = view.superview
        }
        return "active \(NSApp.isActive), key \(window.isKeyWindow), at \(place), over \(chain), log \(drag.log)"
    }

    // MARK: Events

    func press(at point: CGPoint) async throws {
        // A click in a window that isn't in front only brings it there.
        if !window.isKeyWindow {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(200))
        }
        drag.log = []
        post(.leftMouseDown, at: point)
        try await Task.sleep(for: .milliseconds(40))
    }

    func move(from: CGPoint, to: CGPoint) async throws {
        let steps = 14
        for step in 1...steps {
            let part = CGFloat(step) / CGFloat(steps)
            post(.leftMouseDragged, at: CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))
            try await Task.sleep(for: .milliseconds(12))
        }
    }

    func release(at point: CGPoint) async throws {
        post(.leftMouseUp, at: point)
        try await Task.sleep(for: .milliseconds(40))
    }

    /// Longer than every animation in the sidebar.
    func settle() async throws { try await Task.sleep(for: .milliseconds(450)) }

    func escape() {
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53
        ) else { return }
        NSApp.postEvent(event, atStart: false)
    }

    private func post(_ type: NSEvent.EventType, at point: CGPoint) {
        guard let event = NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        ) else { return }
        NSApp.postEvent(event, atStart: false)
    }
}
#endif
