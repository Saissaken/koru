import Foundation

/// Folders inside folders. A nested folder's name holds the folders it's in, like
/// "Work / Docs" (`TabFolder.separator`), so moving one is renaming it and everything inside it.
extension TabList {
    /// Moves a folder, with its tabs and the folders inside it, into another folder (made if it
    /// doesn't exist yet), or to the top level with nil. Its tabs go after the new folder's last
    /// tab, so they show together, on that folder's side of the line. Returns its new name; nil when there's no such folder, the
    /// target is the folder itself or inside it, or the target already holds one with its name.
    @discardableResult
    public mutating func moveFolder(_ name: String, into raw: String?) -> String? {
        guard folder(named: name) != nil else { return nil }
        let parent = TabFolder.name(raw)
        if let parent, TabFolder.isInside(parent, name) { return nil }
        let leaf = TabFolder.leaf(of: name)
        let newName = parent.map { $0 + TabFolder.separator + leaf } ?? leaf
        guard newName != name else { return name }
        var moved = self
        if let parent, moved.folder(named: parent) == nil { moved.folders = moved.allFolders + [TabFolder(name: parent)] }
        let side = parent.flatMap { moved.isPinnedFolder($0, leaving: name) }
        guard moved.renameFolder(name, to: newName) else { return nil }
        for tab in moved.tabs where tab.folder.map({ TabFolder.isInside($0, newName) }) == true { moved.takeSide(side, for: tab.id) }
        // Out to the top level: right below the top-level folder it came out of.
        moved.gather(newName, after: parent ?? TabFolder.root(of: name))
        self = moved
        return newName
    }

    /// Whether `name` can be moved into `target` (nil: the top level) and land somewhere new.
    public func canMoveFolder(_ name: String, into target: String?) -> Bool {
        guard folder(named: name) != nil, TabFolder.parent(of: name) != target else { return false }
        let leaf = TabFolder.leaf(of: name)
        guard let target else { return folder(named: leaf) == nil }
        return !TabFolder.isInside(target, name) && folder(named: target + TabFolder.separator + leaf) == nil
    }

    /// Puts folder `name`'s tabs and folders, in their order, right after the last ones of
    /// `anchor` (another folder, with what's inside it). Stays put when `anchor` has none.
    private mutating func gather(_ name: String, after anchor: String) {
        let inMoved = { (folder: String?) in folder.map { TabFolder.isInside($0, name) } ?? false }
        let inAnchor = { (folder: String?) in folder.map { TabFolder.isInside($0, anchor) } ?? false }
        let movingIDs = tabs.filter { inMoved($0.folder) }.map(\.id)
        if var previous = tabs.last(where: { inAnchor($0.folder) && !inMoved($0.folder) })?.id {
            for id in movingIDs {
                guard let from = index(of: id), let at = index(of: previous) else { continue }
                move(id, to: from < at ? at : at + 1)
                previous = id
            }
        }
        let all = allFolders
        let moving = all.filter { inMoved($0.name) }
        var rest = all.filter { !inMoved($0.name) }
        if let at = rest.lastIndex(where: { inAnchor($0.name) }) {
            rest.insert(contentsOf: moving, at: at + 1)
            folders = rest
        }
    }
}
