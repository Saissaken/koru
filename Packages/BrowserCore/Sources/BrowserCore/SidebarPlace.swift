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

    public init(_ section: SidebarSection, folder: String? = nil, before: UUID? = nil) {
        self.section = section
        self.folder = folder
        self.before = before
    }
}

/// What the sidebar shows, favorites and tabs together, so something can move from any group to
/// any other as one change. Dragging draws the sidebar from a copy where the move already happened:
/// what you see before letting go is what you get.
public struct SidebarContent: Equatable, Sendable {
    public var tabs: TabList
    public var library: ProfileLibrary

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
        return isPinned ? tabs.pinnedLayout(for: shown) : tabs.sidebarLayout(for: shown)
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
        let isPinned = place.section == .pinned
        tabs.update(tab) { $0.pinnedURL = isPinned ? $0.pinnedURL ?? $0.url : nil }
        tabs.setFolder(of: tab, to: place.folder)
        tabs.move(tab, to: storedIndex(of: place, moving: tab))
        return true
    }

    /// The content without a tab or favorite: what's left while it's dragged over another place.
    public func removing(_ id: UUID) -> SidebarContent {
        var rest = self
        if let favorite = favorite(id) {
            rest.library.removeFavorite(favorite.id)
            if let tab = favorite.tabID { rest.tabs = tabs.removing(tab) }
        } else {
            rest.tabs = tabs.removing(id)
        }
        return rest
    }

    private mutating func placeInFavorites(_ id: UUID, before other: UUID?) -> Bool {
        if let favorite = favorite(id) {
            library.moveFavorite(favorite.id, before: other)
            return true
        }
        guard let tab = tabs.tab(id), let url = tab.url else { return false }
        let new = Self.unused(Self.favoriteID(for: id), among: favorites.map(\.id))
        guard library.addFavorite(url: url, title: tab.displayTitle, tab: id, id: new) else { return false }
        // Its tile holds it now: it leaves the pinned tabs.
        tabs.unpin(id)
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

    /// Where in every tab, without `id`, the place is.
    private func storedIndex(of place: SidebarPlace, moving id: Tab.ID) -> Int {
        let others = tabs.tabs.filter { $0.id != id }
        if let before = place.before, let index = others.firstIndex(where: { $0.id == before }) { return index }
        let isPinned = place.section == .pinned
        let shown = Set(listed.map(\.id))
        // After the last tab of the folder, or of the nearest folder around it that has any.
        var folder = place.folder
        while let name = folder {
            let last = others.lastIndex { tab in
                tab.isPinned == isPinned && shown.contains(tab.id) && tab.folder.map { TabFolder.isInside($0, name) } == true
            }
            if let last { return last + 1 }
            folder = TabFolder.parent(of: name)
        }
        guard isPinned else { return others.endIndex }
        return others.lastIndex(where: \.isPinned).map { $0 + 1 } ?? 0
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
