import Foundation

/// A folder of tabs in the sidebar. Tabs name their folder (`Tab.folder`); this keeps the
/// folders' order, the ones still empty, and which are collapsed.
public struct TabFolder: Codable, Sendable, Hashable {
    /// The folder's name, like "Work", or "Work / Docs" for one brought over nested from Arc.
    public var name: String
    public var isCollapsed: Bool
    /// Where a live folder gets its tabs (`LiveFolders.swift`). Nil for a folder you fill yourself.
    public var live: LiveFolder?
    /// Where it shows while it's empty. Nil: after the tabs, below the line.
    public var spot: Spot?

    /// A place for a folder with no tab of its own to say where it is.
    public struct Spot: Codable, Sendable, Hashable {
        public var isPinned: Bool
        /// The tab right below it; nil: the last place of its level.
        public var before: Tab.ID?
    }

    public init(name: String, isCollapsed: Bool = false, live: LiveFolder? = nil) {
        self.name = name
        self.isCollapsed = isCollapsed
        self.live = live
    }

    /// The name a new folder gets when none is given.
    public static let defaultName = "New Folder"
    /// Between the levels of a nested folder's name, as Arc's import writes it.
    public static let separator = " / "

    /// A folder name as typed: trimmed, nil when empty.
    public static func name(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The folder a nested one is in: "Work" for "Work / Docs"; nil at the top level.
    public static func parent(of name: String) -> String? {
        guard let range = name.range(of: separator, options: .backwards) else { return nil }
        return String(name[..<range.lowerBound])
    }

    /// The last level of a folder's name, shown on its header: "Docs" for "Work / Docs".
    public static func leaf(of name: String) -> String {
        guard let range = name.range(of: separator, options: .backwards) else { return name }
        return String(name[range.upperBound...])
    }

    /// The top-level folder it's in, or itself: "Work" for "Work / Docs / Old".
    public static func root(of name: String) -> String {
        guard let range = name.range(of: separator) else { return name }
        return String(name[..<range.lowerBound])
    }

    /// The folders around it, outermost first: "A", "A / B" for "A / B / C".
    public static func ancestors(of name: String) -> [String] {
        var result: [String] = []
        var rest = name
        while let parent = parent(of: rest) {
            result.insert(parent, at: 0)
            rest = parent
        }
        return result
    }

    /// Whether `name` is `folder` or somewhere inside it.
    public static func isInside(_ name: String, _ folder: String) -> Bool {
        name == folder || name.hasPrefix(folder + separator)
    }

    /// The folder right inside `folder` on the way to `name`, which is deeper inside it:
    /// "A / B" from "A" toward "A / B / C".
    static func child(of folder: String, toward name: String) -> String {
        let rest = name.dropFirst(folder.count + separator.count)
        let head = rest.range(of: separator).map { rest[..<$0.lowerBound] } ?? rest
        return folder + separator + head
    }
}

/// A folder's header in the sidebar, with how many tabs it holds.
public struct SidebarFolderHeader: Sendable, Equatable {
    public var folder: TabFolder
    /// Its tabs and the tabs of the folders inside it.
    public var tabCount: Int
    /// 0 at the top level, 1 inside one folder, and so on.
    public var depth = 0
    /// The name shown: the last level of a nested folder's name.
    public var title: String { TabFolder.leaf(of: folder.name) }
}

/// A tab row of the sidebar, with the folder headers drawn right above it. Dragging the row
/// carries only the tab; a drop just above the row lands above its headers too.
public struct SidebarItem: Sendable, Equatable, Identifiable {
    public var headers: [SidebarFolderHeader]
    public var tab: Tab
    /// How far the row is indented: 0 at the top level, 1 in a top-level folder, and so on.
    public var depth = 0
    public var id: Tab.ID { tab.id }
}

/// One line of the sidebar's list. Each folder's header is one row wherever it sits, so the list
/// always updates it instead of drawing a second one.
public enum SidebarRow: Sendable, Equatable, Identifiable {
    public enum Key: Hashable, Sendable {
        case folder(String)
        case tab(Tab.ID)
    }

    case folder(SidebarFolderHeader)
    /// `index` counts the tab rows only, from 0.
    case tab(Tab, index: Int, depth: Int)

    public var id: Key {
        switch self {
        case .folder(let header): .folder(header.folder.name)
        case .tab(let tab, _, _): .tab(tab.id)
        }
    }
}

/// The sidebar's tab list: tab rows, then the headers of folders with no row to sit on (empty
/// ones, and collapsed ones at the end).
public struct SidebarLayout: Sendable, Equatable {
    public var items: [SidebarItem]
    public var trailing: [SidebarFolderHeader]
    public var tabs: [Tab] { items.map(\.tab) }
    /// Headers and tabs, top to bottom.
    public var rows: [SidebarRow] {
        items.enumerated().flatMap { index, item -> [SidebarRow] in
            item.headers.map(SidebarRow.folder) + [.tab(item.tab, index: index, depth: item.depth)]
        } + trailing.map(SidebarRow.folder)
    }
}

extension TabList {
    /// Every folder, in the sidebar's order: the saved ones, then any a tab names that isn't saved.
    /// The folders a nested one is in are listed too, before it.
    public var allFolders: [TabFolder] {
        let saved = Dictionary(folders.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [TabFolder] = []
        var known = Set<String>()
        for name in folders.map(\.name) + tabs.compactMap(\.folder) where !known.contains(name) {
            for level in TabFolder.ancestors(of: name) + [name] where known.insert(level).inserted {
                result.append(saved[level] ?? TabFolder(name: level))
            }
        }
        return result
    }

    public func folder(named name: String) -> TabFolder? { allFolders.first { $0.name == name } }

    /// Adds an empty folder at the end and returns its name: `name`, or "New Folder", with a
    /// number after it when a folder already has that name.
    @discardableResult
    public mutating func createFolder(named name: String? = nil) -> String {
        let base = TabFolder.name(name) ?? TabFolder.defaultName
        let taken = Set(allFolders.map(\.name))
        var unique = base
        var number = 2
        while taken.contains(unique) {
            unique = "\(base) \(number)"
            number += 1
        }
        folders = allFolders + [TabFolder(name: unique)]
        return unique
    }

    /// Renames a folder, and the folders inside it. False when there's no such folder, the new
    /// name is empty, or another folder has it.
    @discardableResult
    public mutating func renameFolder(_ name: String, to newName: String) -> Bool {
        guard let newName = TabFolder.name(newName), folder(named: name) != nil else { return false }
        guard newName != name else { return true }
        guard folder(named: newName) == nil else { return false }
        let renamed = allFolders.map { folder in
            var folder = folder
            folder.name = Self.renamed(folder.name, from: name, to: newName) ?? folder.name
            return folder
        }
        // A folder inside it can't take the name of one that's already there, like "B / X".
        guard Set(renamed.map(\.name)).count == renamed.count else { return false }
        folders = renamed
        for tab in tabs {
            if let folder = tab.folder, let renamed = Self.renamed(folder, from: name, to: newName) {
                update(tab.id) { $0.folder = renamed }
            }
        }
        return true
    }

    /// Removes a folder. Its tabs stay open, one level up (at the top level for most folders);
    /// folders inside it move up with them. False when there's no such folder.
    @discardableResult
    public mutating func deleteFolder(_ name: String) -> Bool {
        guard folder(named: name) != nil else { return false }
        let parent = TabFolder.parent(of: name)
        let replace: (String) -> String? = { folder in
            guard folder != name else { return parent }
            guard folder.hasPrefix(name + TabFolder.separator) else { return folder }
            let rest = String(folder.dropFirst(name.count + TabFolder.separator.count))
            return parent.map { $0 + TabFolder.separator + rest } ?? rest
        }
        var seen = Set<String>()
        folders = allFolders.compactMap { folder in
            guard let kept = replace(folder.name), seen.insert(kept).inserted else { return nil }
            var moved = folder
            moved.name = kept
            return moved
        }
        for tab in tabs where tab.folder != nil {
            update(tab.id) { $0.folder = $0.folder.flatMap(replace) }
        }
        return true
    }

    /// Collapses or opens a folder; without `collapsed`, the opposite of now. Returns the new
    /// state, nil when there's no such folder.
    @discardableResult
    public mutating func setFolder(_ name: String, collapsed: Bool? = nil) -> Bool? {
        var all = allFolders
        guard let i = all.firstIndex(where: { $0.name == name }) else { return nil }
        all[i].isCollapsed = collapsed ?? !all[i].isCollapsed
        folders = all
        return all[i].isCollapsed
    }

    /// Files a tab in a folder where it is, without moving it (a drag already put it there);
    /// nil or empty takes it out. Makes the folder if it doesn't exist yet.
    public mutating func setFolder(of id: Tab.ID, to raw: String?) {
        let name = TabFolder.name(raw)
        guard tab(id) != nil else { return }
        if let name, folder(named: name) == nil { folders = allFolders + [TabFolder(name: name)] }
        update(id) { $0.folder = name }
    }

    /// Files a tab in a folder, made if it doesn't exist yet, as the folder's last tab; nil takes
    /// it out to the top level, right below the folder it was in. It goes to the side of the line
    /// that folder is on (`isPinnedFolder`).
    public mutating func moveTab(_ id: Tab.ID, toFolder raw: String?) {
        guard let current = tab(id) else { return }
        let name = TabFolder.name(raw)
        guard current.folder != name else { return }
        if let name { takeSide(isPinnedFolder(name), for: id) }
        if let name, folder(named: name) == nil { folders = allFolders + [TabFolder(name: name)] }
        // A folder's tabs, with the folders inside it, stay together: after its last tab, or
        // after the last one of the top-level folder it came out of.
        update(id) { $0.folder = name }
        guard let anchor = name ?? current.folder.map(TabFolder.root(of:)) else { return }
        let others = tabs.filter { $0.id != id && $0.folder.map { TabFolder.isInside($0, anchor) } == true }
        // Right after `last` once the tab is taken out of the list.
        guard let last = others.last, let at = tabs.map(\.id).filter({ $0 != id }).firstIndex(of: last.id) else { return }
        move(id, to: at + 1)
    }

    /// The folder a tab dragged in the sidebar lands in, at `index` of the sidebar's rows
    /// without it: the folder of the row above, so right under a folder's last tab is still that
    /// folder, and above a folder's header (before its first tab) is the group above. A tab
    /// already in a folder may also go first in it. Never a collapsed folder: its rows are hidden.
    public func folder(dropping id: Tab.ID, at index: Int, in layout: SidebarLayout) -> String? {
        let items = Self.items(of: layout, without: id)
        let current = tab(id)?.folder
        if let current, items.indices.contains(index), items[index].headers.last?.folder.name == current,
           !isHidden(current) {
            return current
        }
        guard index > 0, items.indices.contains(index - 1), let above = items[index - 1].tab.folder,
              !isHidden(above) else { return nil }
        return above
    }

    /// Whether a folder's rows are hidden: it, or a folder it's in, is collapsed.
    func isHidden(_ name: String) -> Bool {
        let collapsed = Set(allFolders.filter(\.isCollapsed).map(\.name))
        return (TabFolder.ancestors(of: name) + [name]).contains { collapsed.contains($0) }
    }

    /// The place in `tabs` (every tab) that puts a dragged tab at `index` of the sidebar's rows
    /// without it. Above a row with folder headers is above those folders too: before the first
    /// of their tabs, even hidden ones. The same whatever the tab's place now, so moves queued
    /// during a drag land where the pointer was.
    public func storedIndex(placing id: Tab.ID, at index: Int, in layout: SidebarLayout) -> Int {
        let items = Self.items(of: layout, without: id)
        let all = tabs.map(\.id).filter { $0 != id }
        let place = min(max(index, 0), items.endIndex)
        guard place < items.endIndex else { return all.endIndex }
        let item = items[place]
        let firstOfFolder = item.headers.first.flatMap { header in
            tabs.first { $0.id != id && $0.folder.map { TabFolder.isInside($0, header.folder.name) } == true }?.id
        }
        let target = firstOfFolder.flatMap(all.firstIndex(of:)) ?? all.firstIndex(of: item.tab.id) ?? all.endIndex
        return min(target, all.firstIndex(of: item.tab.id) ?? all.endIndex)
    }

    /// The layout's rows without one tab; headers drawn above it move to the row below.
    static func items(of layout: SidebarLayout, without id: Tab.ID) -> [SidebarItem] {
        var result: [SidebarItem] = []
        var carried: [SidebarFolderHeader] = []
        for item in layout.items {
            if item.tab.id == id {
                carried = item.headers
                continue
            }
            result.append(SidebarItem(headers: carried + item.headers, tab: item.tab, depth: item.depth))
            carried = []
        }
        return result
    }

    /// The sidebar below the line for `listed` tabs, the ones not pinned: tabs at the top level where they are, each folder's header
    /// with all of its tabs where its first tab is, and empty folders at the end. Inside a folder,
    /// its own tabs and the folders inside it go the same way, one level in. A collapsed folder
    /// shows only its header, and the selected tab if it's inside.
    public func sidebarLayout(for listed: [Tab]) -> SidebarLayout {
        layout(for: listed, isPinned: false)
    }

    /// The sidebar above the line for `listed` pinned tabs, laid out like the rest. A folder shows
    /// here when a pinned tab is in it; an empty one, when its top-level folder is only here.
    public func pinnedLayout(for listed: [Tab]) -> SidebarLayout {
        layout(for: listed, isPinned: true)
    }

    /// `showsSelected`: whether a collapsed folder shows the selected tab.
    func layout(for listed: [Tab], isPinned: Bool, showsSelected: Bool = true) -> SidebarLayout {
        let folders = foldersByLine()
        var builder = SidebarLayoutBuilder(folders: isPinned ? folders.above : folders.below, selectedID: showsSelected ? selectedID : nil)
        builder.build(listed)
        return SidebarLayout(items: builder.items, trailing: builder.pending)
    }

    /// The folders shown above the line and below it. One with pinned and everyday tabs is in both.
    private func foldersByLine() -> (above: [TabFolder], below: [TabFolder]) {
        let all = allFolders
        let pinned = Set(tabs.filter(\.isPinned).compactMap(\.folder))
        let filled = Set(tabs.compactMap { $0.folder.map(TabFolder.root(of:)) })
        let emptyAbove = Set(all.filter { $0.spot?.isPinned == true && TabFolder.root(of: $0.name) == $0.name && !filled.contains($0.name) }.map(\.name))
        guard !pinned.isEmpty || !emptyAbove.isEmpty else { return ([], all) }
        let roots = Set(pinned.map(TabFolder.root(of:))).union(emptyAbove)
        let withAncestors = { (names: Set<String>) in names.union(names.flatMap(TabFolder.ancestors(of:))) }
        let above = withAncestors(pinned)
        let below = withAncestors(Set(tabs.filter { !$0.isPinned }.compactMap(\.folder)))
        return (
            all.filter { above.contains($0.name) || (roots.contains(TabFolder.root(of: $0.name)) && !below.contains($0.name)) },
            all.filter { below.contains($0.name) || !roots.contains(TabFolder.root(of: $0.name)) }
        )
    }

    /// `folder` with `name` at its start replaced by `newName`; nil when it isn't `name` or inside it.
    static func renamed(_ folder: String, from name: String, to newName: String) -> String? {
        if folder == name { return newName }
        guard folder.hasPrefix(name + TabFolder.separator) else { return nil }
        return newName + folder.dropFirst(name.count)
    }

    /// A tab closed: the empty folders right above it are now above the next one.
    mutating func keepSpots(before closed: Tab, at index: Int) {
        guard folders.contains(where: { $0.spot?.before == closed.id }) else { return }
        let next = tabs[index...].first { $0.isPinned == closed.isPinned }?.id
        for i in folders.indices where folders[i].spot?.before == closed.id { folders[i].spot?.before = next }
    }
}

/// Lays out the sidebar's rows, folder by folder (`TabList.sidebarLayout(for:)`).
private struct SidebarLayoutBuilder {
    let byName: [String: TabFolder]
    /// The folders right inside each one, in order; top-level ones under "".
    let children: [String: [String]]
    let selectedID: Tab.ID?
    var items: [SidebarItem] = []
    /// Headers waiting for the next row; those left at the end are the trailing ones.
    var pending: [SidebarFolderHeader] = []
    var shown = Set<String>()
    /// The folder of each tab an empty folder is right above.
    private var marks: [Tab.ID: String?] = [:]

    private enum Element: Hashable {
        case tab(Tab.ID)
        case folder(String)
    }

    init(folders: [TabFolder], selectedID: Tab.ID?) {
        byName = Dictionary(folders.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var children: [String: [String]] = [:]
        for folder in folders { children[TabFolder.parent(of: folder.name) ?? "", default: []].append(folder.name) }
        self.children = children
        self.selectedID = selectedID
    }

    mutating func build(_ listed: [Tab]) {
        let wanted = Set(byName.values.compactMap { $0.spot?.before })
        if !wanted.isEmpty { for tab in listed where wanted.contains(tab.id) { marks[tab.id] = .some(tab.folder) } }
        var byRoot: [String: [Tab]] = [:]
        for tab in listed { if let folder = tab.folder { byRoot[TabFolder.root(of: folder), default: []].append(tab) } }
        let empty = emptyFolders(in: nil) { byRoot[$0] == nil }
        for tab in listed {
            guard let folder = tab.folder else {
                addEmpty(empty[.tab(tab.id)], depth: 0)
                row(tab, depth: 0)
                continue
            }
            let root = TabFolder.root(of: folder)
            if !shown.contains(root) {
                addEmpty(empty[.folder(root)], depth: 0)
                add(root, depth: 0, tabs: byRoot[root] ?? [])
            }
        }
        for name in children[""] ?? [] where !shown.contains(name) { add(name, depth: 0, tabs: []) }
    }

    /// A folder's header, then `tabs` (every listed tab inside it, deeper ones too) in their order.
    private mutating func add(_ name: String, depth: Int, tabs: [Tab]) {
        shown.insert(name)
        let folder = byName[name] ?? TabFolder(name: name)
        pending.append(SidebarFolderHeader(folder: folder, tabCount: tabs.count, depth: depth))
        if folder.isCollapsed {
            if let selected = tabs.first(where: { $0.id == selectedID }) { row(selected, depth: depth + 1) }
            return
        }
        var byChild: [String: [Tab]] = [:]
        for tab in tabs {
            guard let inner = tab.folder, inner != name else { continue }
            byChild[TabFolder.child(of: name, toward: inner), default: []].append(tab)
        }
        let empty = emptyFolders(in: name) { byChild[$0] == nil }
        for tab in tabs {
            guard let inner = tab.folder, inner != name else {
                addEmpty(empty[.tab(tab.id)], depth: depth + 1)
                row(tab, depth: depth + 1)
                continue
            }
            let child = TabFolder.child(of: name, toward: inner)
            if !shown.contains(child) {
                addEmpty(empty[.folder(child)], depth: depth + 1)
                add(child, depth: depth + 1, tabs: byChild[child] ?? [])
            }
        }
        for child in children[name] ?? [] where !shown.contains(child) { add(child, depth: depth + 1, tabs: []) }
    }

    /// The empty folders right inside `level` that have a place of their own, by what's below them there.
    private func emptyFolders(in level: String?, isEmpty: (String) -> Bool) -> [Element: [String]] {
        guard !marks.isEmpty else { return [:] }
        var result: [Element: [String]] = [:]
        for name in children[level ?? ""] ?? [] where isEmpty(name) {
            guard let mark = byName[name]?.spot?.before, let folder = marks[mark], let below = element(of: mark, in: folder, at: level) else { continue }
            result[below, default: []].append(name)
        }
        return result
    }

    /// What holds a tab at a level: itself or the folder it's in there; nil when it isn't in that level.
    private func element(of tab: Tab.ID, in folder: String?, at level: String?) -> Element? {
        guard folder != level else { return .tab(tab) }
        guard let folder else { return nil }
        guard let level else { return .folder(TabFolder.root(of: folder)) }
        return TabFolder.isInside(folder, level) ? .folder(TabFolder.child(of: level, toward: folder)) : nil
    }

    private mutating func addEmpty(_ names: [String]?, depth: Int) {
        for name in names ?? [] where !shown.contains(name) { add(name, depth: depth, tabs: []) }
    }

    private mutating func row(_ tab: Tab, depth: Int) {
        items.append(SidebarItem(headers: pending, tab: tab, depth: depth))
        pending = []
    }
}
