import Foundation

/// A folder of tabs in the sidebar. Tabs name their folder (`Tab.folder`); this keeps the
/// folders' order, the ones still empty, and which are collapsed.
public struct TabFolder: Codable, Sendable, Hashable {
    /// The folder's name, like "Work", or "Work / Docs" for one brought over nested from Arc.
    public var name: String
    public var isCollapsed: Bool

    public init(name: String, isCollapsed: Bool = false) {
        self.name = name
        self.isCollapsed = isCollapsed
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
}

/// A folder's header in the sidebar, with how many tabs it holds.
public struct SidebarFolderHeader: Sendable, Equatable {
    public var folder: TabFolder
    public var tabCount: Int
}

/// A tab row of the sidebar, with the folder headers drawn right above it. Dragging the row
/// carries only the tab; a drop just above the row lands above its headers too.
public struct SidebarItem: Sendable, Equatable, Identifiable {
    public var headers: [SidebarFolderHeader]
    public var tab: Tab
    public var id: Tab.ID { tab.id }
}

/// The sidebar's tab list: tab rows, then the headers of folders with no row to sit on (empty
/// ones, and collapsed ones at the end).
public struct SidebarLayout: Sendable, Equatable {
    public var items: [SidebarItem]
    public var trailing: [SidebarFolderHeader]
    public var tabs: [Tab] { items.map(\.tab) }
}

extension TabList {
    /// Every folder, in the sidebar's order: the saved ones, then any a tab names that isn't saved.
    public var allFolders: [TabFolder] {
        var result = folders
        var known = Set(folders.map(\.name))
        for name in tabs.compactMap(\.folder) where !known.contains(name) {
            known.insert(name)
            result.append(TabFolder(name: name))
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
        folders = allFolders.map { folder in
            var folder = folder
            folder.name = Self.renamed(folder.name, from: name, to: newName) ?? folder.name
            return folder
        }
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
        let parent = Self.parent(of: name)
        let replace: (String) -> String? = { folder in
            guard folder != name else { return parent }
            guard folder.hasPrefix(name + TabFolder.separator) else { return folder }
            let rest = String(folder.dropFirst(name.count + TabFolder.separator.count))
            return parent.map { $0 + TabFolder.separator + rest } ?? rest
        }
        var seen = Set<String>()
        folders = allFolders.compactMap { folder in
            guard let kept = replace(folder.name), seen.insert(kept).inserted else { return nil }
            return TabFolder(name: kept, isCollapsed: folder.isCollapsed)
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
    /// it out to the top level, right below the folder it was in.
    public mutating func moveTab(_ id: Tab.ID, toFolder raw: String?) {
        guard let current = tab(id) else { return }
        let name = TabFolder.name(raw)
        guard current.folder != name else { return }
        if let name, folder(named: name) == nil { folders = allFolders + [TabFolder(name: name)] }
        let old = current.folder
        // A folder's tabs stay together: after its last tab, or the old folder's.
        let anchor = name ?? old
        let others = tabs.filter { $0.id != id && $0.folder == anchor }
        update(id) { $0.folder = name }
        // Right after `last` once the tab is taken out of the list.
        guard let last = others.last, let at = tabs.map(\.id).filter({ $0 != id }).firstIndex(of: last.id) else { return }
        move(id, to: at + 1)
    }

    /// The folder a tab dragged in the sidebar lands in: the one of the row it's dropped under.
    /// `displayed` is the sidebar's tab rows without the dragged tab; `index` is its new place
    /// among them. Right under a folder's last tab is still that folder; above a folder's header
    /// (before its first tab) is the group above.
    public static func folder(droppingAt index: Int, among displayed: [Tab]) -> String? {
        guard index > 0, displayed.indices.contains(index - 1) else { return nil }
        return displayed[index - 1].folder
    }

    /// The sidebar for `listed` tabs: tabs at the top level where they are, each folder's header
    /// with all of its tabs where its first tab is, and empty folders at the end. A collapsed
    /// folder shows only its header, and the selected tab if it's inside.
    public func sidebarLayout(for listed: [Tab]) -> SidebarLayout {
        let all = allFolders
        let byName = Dictionary(all.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var grouped: [String: [Tab]] = [:]
        for tab in listed { if let folder = tab.folder { grouped[folder, default: []].append(tab) } }
        var items: [SidebarItem] = []
        var pending: [SidebarFolderHeader] = []
        var shown = Set<String>()
        for tab in listed {
            guard let name = tab.folder else {
                items.append(SidebarItem(headers: pending, tab: tab))
                pending = []
                continue
            }
            guard shown.insert(name).inserted else { continue }
            let folder = byName[name] ?? TabFolder(name: name)
            let members = grouped[name] ?? []
            pending.append(SidebarFolderHeader(folder: folder, tabCount: members.count))
            for member in members where !folder.isCollapsed || member.id == selectedID {
                items.append(SidebarItem(headers: pending, tab: member))
                pending = []
            }
        }
        for folder in all where !shown.contains(folder.name) {
            pending.append(SidebarFolderHeader(folder: folder, tabCount: 0))
        }
        return SidebarLayout(items: items, trailing: pending)
    }

    /// `folder` with `name` at its start replaced by `newName`; nil when it isn't `name` or inside it.
    static func renamed(_ folder: String, from name: String, to newName: String) -> String? {
        if folder == name { return newName }
        guard folder.hasPrefix(name + TabFolder.separator) else { return nil }
        return newName + folder.dropFirst(name.count)
    }

    static func parent(of name: String) -> String? {
        guard let range = name.range(of: TabFolder.separator, options: .backwards) else { return nil }
        return String(name[..<range.lowerBound])
    }
}
