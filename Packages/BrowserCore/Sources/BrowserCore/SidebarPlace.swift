import Foundation

/// The sidebar's three groups of tabs, top to bottom.
public enum SidebarSection: String, Sendable, CaseIterable {
    case favorites, pinned, tabs
}

/// One exact place in the sidebar, for `tabs.place` and for dragging.
public struct SidebarPlace: Equatable, Sendable {
    public var section: SidebarSection
    /// The folder it's in; nil at the top level. Favorites have no folders.
    public var folder: String?
    /// The tab (or favorite) right after this place; nil: the last place of the folder or the section.
    public var before: UUID?
    /// The folder right after this place, when it's a folder and not a tab.
    public var beforeFolder: String?

    public init(_ section: SidebarSection, folder: String? = nil, before: UUID? = nil, beforeFolder: String? = nil) {
        self.section = section
        self.folder = folder
        self.before = before
        self.beforeFolder = beforeFolder
    }

    /// What folder `name` is called once it's here: "Docs" in "Work" is "Work / Docs".
    public func name(of name: String) -> String {
        let leaf = TabFolder.leaf(of: name)
        return folder.map { $0 + TabFolder.separator + leaf } ?? leaf
    }
}

/// What the sidebar shows, favorites and tabs together, so something can move from any group to
/// any other as one change. Dragging draws the sidebar from a copy where the move already happened:
/// what you see before letting go is what you get.
public struct SidebarContent: Equatable, Sendable {
    public var tabs: TabList
    public var library: ProfileLibrary
    /// The folder being dragged: only its header shows, not even the selected tab in it.
    var lifted: String?

    public init(tabs: TabList, library: ProfileLibrary) {
        self.tabs = tabs
        self.library = library
    }

    public var favorites: [Favorite] { library.favorites }
    /// Every tab but those a favorite holds.
    public var listed: [Tab] { library.listedTabs(in: tabs) }

    /// The rows above the line (`.pinned`) or below it (`.tabs`), with their folders.
    public func layout(_ section: SidebarSection) -> SidebarLayout {
        let isPinned = section == .pinned
        let shown = listed.filter { $0.isPinned == isPinned }
        let hidesSelected = lifted.map { lifted in tabs.selected?.folder.map { TabFolder.isInside($0, lifted) } ?? false } ?? false
        return tabs.layout(for: shown, isPinned: isPinned, showsSelected: !hidesSelected)
    }

    /// The favorite `id` names: by its own id, or by the tab it holds.
    public func favorite(_ id: UUID) -> Favorite? {
        library.favorite(owning: id) ?? favorites.first { $0.id == id }
    }

    /// Whether `id` can go in a section: only a page that isn't a favorite yet can become one, while
    /// there's room, and only a tab with a page can be pinned.
    public func accepts(_ id: UUID, in section: SidebarSection) -> Bool {
        if favorite(id) != nil { return true }
        guard let tab = tabs.tab(id) else { return false }
        switch section {
        case .favorites:
            guard let url = tab.url, Favorite.siteKey(url) != nil else { return false }
            return !library.isFavoritesFull && !library.isFavorite(url)
        case .pinned: return tab.url != nil || tab.isPinned
        case .tabs: return true
        }
    }

    /// Moves a tab or a favorite to `place`, from any group to any other. A favorite with no open
    /// tab becomes a sleeping one. False, and nothing changes, when it can't go there.
    @discardableResult
    public mutating func place(_ id: UUID, at place: SidebarPlace) -> Bool {
        guard accepts(id, in: place.section) else { return false }
        if place.section == .favorites { return placeInFavorites(id, before: place.before) }
        guard let tab = takeOutOfFavorites(id) else { return false }
        var order = SidebarOrder(self)
        order.move(.tab(tab), to: place)
        order.apply(to: &tabs)
        return true
    }

    /// Whether a folder can go in a section with everything in it. Not to the favorites; pinned only
    /// when each of its tabs has a page and none of it is live, since a live folder's tabs come and go.
    public func accepts(folder name: String, in section: SidebarSection) -> Bool {
        guard tabs.folder(named: name) != nil else { return false }
        switch section {
        case .favorites: return false
        case .tabs: return true
        case .pinned:
            let isInside = { (folder: String?) in folder.map { TabFolder.isInside($0, name) } ?? false }
            return !tabs.allFolders.contains { isInside($0.name) && $0.live != nil }
                && listed.allSatisfy { !isInside($0.folder) || $0.url != nil || $0.isPinned }
        }
    }

    /// Whether a folder can go to `place`: not into itself, nor next to another with its name.
    public func accepts(folder name: String, at place: SidebarPlace) -> Bool {
        guard accepts(folder: name, in: place.section) else { return false }
        if let parent = place.folder, TabFolder.isInside(parent, name) { return false }
        let new = place.name(of: name)
        return new == name || tabs.folder(named: new) == nil
    }

    /// Moves a folder, with its tabs and the folders in it, to `place`. False, and nothing changes,
    /// when it can't go there.
    @discardableResult
    public mutating func place(folder name: String, at place: SidebarPlace) -> Bool {
        guard accepts(folder: name, at: place) else { return false }
        var order = SidebarOrder(self)
        order.move(.folder(name), to: place)
        order.apply(to: &tabs)
        return true
    }

    /// The content without a tab or favorite: what's left while it's dragged over another place.
    public func removing(_ id: UUID) -> SidebarContent {
        var rest = self
        // A folder it leaves empty stays where it is.
        var order = SidebarOrder(self)
        order.remove(.tab(id))
        order.apply(to: &rest.tabs)
        if let favorite = favorite(id) {
            rest.library.removeFavorite(favorite.id)
            if let tab = favorite.tabID { rest.tabs = rest.tabs.removing(tab) }
        } else {
            rest.tabs = rest.tabs.removing(id)
        }
        return rest
    }

    /// The content without a folder and everything in it.
    func removing(folder name: String) -> SidebarContent {
        let isInside = { (folder: String?) in folder.map { TabFolder.isInside($0, name) } ?? false }
        var order = SidebarOrder(self)
        order.remove(.folder(name))
        var rest = self
        rest.tabs.folders = tabs.allFolders.filter { !isInside($0.name) }
        for tab in tabs.tabs where isInside(tab.folder) { rest.tabs = rest.tabs.removing(tab.id) }
        order.apply(to: &rest.tabs)
        return rest
    }

    public func removing(_ item: SidebarMovable) -> SidebarContent {
        switch item {
        case .tab(let id): removing(id)
        case .folder(let name): removing(folder: name)
        }
    }

    private mutating func placeInFavorites(_ id: UUID, before other: UUID?) -> Bool {
        if let favorite = favorite(id) {
            library.moveFavorite(favorite.id, before: other)
            return true
        }
        guard let tab = tabs.tab(id), let url = tab.url else { return false }
        var order = SidebarOrder(self)
        order.remove(.tab(id))
        let new = Self.unused(Self.favoriteID(for: id), among: favorites.map(\.id))
        guard library.addFavorite(url: url, title: tab.displayTitle, tab: id, id: new) else { return false }
        // Its tile holds it now: it leaves the pinned tabs.
        tabs.unpin(id)
        order.apply(to: &tabs)
        library.moveFavorite(new, before: other)
        return true
    }

    /// The tab to place: the one named, the one a favorite held, or a new sleeping one for a
    /// favorite whose tab isn't open.
    private mutating func takeOutOfFavorites(_ id: UUID) -> Tab.ID? {
        guard let favorite = favorite(id) else { return tabs.tab(id)?.id }
        library.removeFavorite(favorite.id)
        if let tab = favorite.tabID, tabs.tab(tab) != nil {
            // The page the favorite kept, not the one its tab wandered to.
            tabs.update(tab) { $0.pinnedURL = favorite.url }
            return tab
        }
        let new = Tab(id: Self.unused(Self.tabID(for: favorite.id), among: tabs.tabs.map(\.id)), url: favorite.url, title: favorite.title)
        tabs.append(new)
        return new.id
    }

    // MARK: Ids

    /// The id of the favorite a tab becomes, always the same for the tab: the tile drawn while you
    /// drag and the one that stays after the drop are one view, so nothing blinks.
    public static func favoriteID(for tab: Tab.ID) -> Favorite.ID { flipped(tab, with: 0xFA) }
    /// The id of the tab made for a favorite with none open. Another flip than `favoriteID`, so
    /// going back and forth never brings back the id of a tab closed before.
    public static func tabID(for favorite: Favorite.ID) -> Tab.ID { flipped(favorite, with: 0x7B) }

    private static func flipped(_ id: UUID, with mask: UInt8) -> UUID {
        var bytes = id.uuid
        bytes.15 ^= mask
        return UUID(uuid: bytes)
    }

    private static func unused(_ id: UUID, among taken: [UUID]) -> UUID { taken.contains(id) ? UUID() : id }
}
