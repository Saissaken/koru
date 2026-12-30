import Foundation

/// Pinned tabs, as in Arc: they sit above the line at the top of the sidebar, are never archived,
/// and closing one takes it back to the page it was pinned on instead of closing it.
/// See docs/features/pinned-tabs.md.
extension Tab {
    /// Whether a pinned tab has wandered off the page it keeps: another address, ignoring http or
    /// https, "www.", a trailing slash and the #fragment. False for a tab that isn't pinned.
    public var hasLeftPinnedPage: Bool {
        guard let pinnedURL, let url else { return false }
        return Favorite.pageKey(url) != Favorite.pageKey(pinnedURL)
    }

    /// Whether the tab's row offers its close button. A pinned tab that isn't open (no loaded page,
    /// not on screen) has nothing to close; any other tab always leaves the list when closed.
    public func offersClose(isOpen: Bool) -> Bool { isOpen || !isPinned }
}

extension TabList {
    /// The pinned tabs, in the sidebar's order.
    public var pinnedTabs: [Tab] { tabs.filter(\.isPinned) }

    /// What Clean Up (`tabs.cleanUp`) closes: every tab of `listed` below the line, folders' tabs
    /// too, except `kept` ones (tabs an agent is working in).
    public static func cleanUpIDs(in listed: [Tab], keeping kept: Set<Tab.ID> = []) -> [Tab.ID] {
        listed.filter { !$0.isPinned && !kept.contains($0.id) }.map(\.id)
    }

    /// Pins a tab on the page it shows now, as the pinned tabs' last, or at `position` among them.
    /// Pinning a pinned tab moves it and keeps its page and its folder. A tab from below the line
    /// leaves the folder it was in there. `folder` files it in one ("" for none), made if needed.
    /// False when there's no such tab or it has no page yet.
    @discardableResult
    public mutating func pin(_ id: Tab.ID, at position: Int? = nil, folder: String? = nil) -> Bool {
        guard let tab = tab(id), let page = tab.pinnedURL ?? tab.url else { return false }
        update(id) {
            $0.pinnedURL = page
            if folder == nil, !tab.isPinned { $0.folder = nil }
        }
        if let folder { setFolder(of: id, to: folder) }
        let rest = tabs.filter { $0.id != id }
        let pinned = rest.indices.filter { rest[$0].isPinned }
        let place = min(max(position ?? pinned.count, 0), pinned.count)
        // Right before the pinned tab now at `place`, or right after the last one.
        let target = place < pinned.count ? pinned[place] : (pinned.last.map { $0 + 1 } ?? 0)
        move(id, to: target)
        return true
    }

    /// Unpins a tab: it stays open, first in the list below the line and out of its folder, which
    /// stays above. False if it wasn't pinned.
    @discardableResult
    public mutating func unpin(_ id: Tab.ID) -> Bool {
        guard tab(id)?.isPinned == true else { return false }
        update(id) {
            $0.pinnedURL = nil
            $0.folder = nil
        }
        let rest = tabs.filter { $0.id != id }
        move(id, to: rest.firstIndex { !$0.isPinned } ?? rest.endIndex)
        return true
    }

    /// The place among the pinned tabs that puts a dragged one at `index` of the rows above the
    /// line without it (`pinnedLayout(for:)`), for `pin(_:at:folder:)`.
    public func pinnedPosition(placing id: Tab.ID, at index: Int, in layout: SidebarLayout) -> Int {
        let stored = storedIndex(placing: id, at: index, in: layout)
        return tabs.filter { $0.id != id }.prefix(stored).filter(\.isPinned).count
    }

    /// Whether folder `name` is above the line: true when only pinned tabs are in it or beside it
    /// in its top-level folder, false when none is, nil when it can't be told (empty, mixed, or a
    /// live folder, whose tabs come and go). `leaving` out a folder skips what's inside that one.
    func isPinnedFolder(_ name: String, leaving moved: String? = nil) -> Bool? {
        guard folder(named: name)?.live == nil else { return nil }
        let root = TabFolder.root(of: name)
        let states = Set(tabs.filter { tab in
            guard let folder = tab.folder, TabFolder.isInside(folder, root) else { return false }
            return moved.map { !TabFolder.isInside(folder, $0) } ?? true
        }.map(\.isPinned))
        return states.isEmpty ? folder(named: root)?.spot?.isPinned : states.count == 1 ? states.first : nil
    }

    /// Puts a tab on the side of the line its new folder is on: filed in a pinned folder, it's
    /// pinned on the page it shows; filed in one below the line, it's an everyday tab.
    mutating func takeSide(_ isPinned: Bool?, for id: Tab.ID) {
        guard let isPinned else { return }
        update(id) { $0.pinnedURL = isPinned ? $0.pinnedURL ?? $0.url : nil }
    }

    /// What closing a pinned tab does to the list: it stays, leaves the screen (and any split) and
    /// the tab used before it comes forward. Returns the page it goes back to; nil if it isn't pinned.
    public mutating func leavePinned(_ id: Tab.ID, at date: Date = Date()) -> URL? {
        guard let tab = tab(id), let page = tab.pinnedURL else { return nil }
        if split?.contains(id) == true { closeSplit() }
        if selectedID == id, let previous = recentlyUsedIDs.first(where: { $0 != id }) {
            select(previous, at: date)
        }
        // The title of the page it wandered to goes; the site's name shows until the page loads.
        update(id) {
            $0.url = page
            $0.title = ""
        }
        return page
    }
}
