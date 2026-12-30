import Foundation

/// A site in the favorites grid above the tabs.
public struct Favorite: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var url: URL
    public var title: String
    /// The tab this favorite owns, like a pinned tab. It shows as the tile, not in the tab list.
    public var tabID: Tab.ID?

    public init(id: UUID = UUID(), url: URL, title: String, tabID: Tab.ID? = nil) {
        self.id = id
        self.url = url
        self.title = title
        self.tabID = tabID
    }

    /// Whether a tab is showing this favorite's site: same host, ignoring "www.".
    public func matches(_ tabURL: URL?) -> Bool {
        guard let a = Self.siteKey(url), let b = tabURL.flatMap(Self.siteKey) else { return false }
        return a == b
    }

    /// Whether a tab has wandered off the saved page: another address, ignoring http or https,
    /// "www.", a trailing slash and the #fragment. A tab with no page yet hasn't.
    public func hasWandered(_ tabURL: URL?) -> Bool {
        guard let tabURL else { return false }
        return Self.pageKey(tabURL) != Self.pageKey(url)
    }

    static func pageKey(_ url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        parts.fragment = nil
        if parts.scheme?.lowercased() == "http" { parts.scheme = "https" }
        parts.host = siteKey(url)
        if parts.path.hasSuffix("/") { parts.path.removeLast() }
        return parts.string ?? url.absoluteString
    }

    static func siteKey(_ url: URL) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        return HostName.withoutWWW(host)
    }
}

/// The sites of a profile's favorites. `contains` answers like `ProfileLibrary.isFavorite`.
public struct FavoriteSites: Sendable, Equatable {
    let keys: Set<String>

    public func contains(_ url: URL?) -> Bool {
        guard let key = url.flatMap(Favorite.siteKey) else { return false }
        return keys.contains(key)
    }
}

/// A saved page with its folder, brought over from another browser.
public struct Bookmark: Identifiable, Hashable, Codable, Sendable {
    public var url: URL
    public var title: String
    /// Like "Bookmarks Bar / Recipes". Nil at the top level.
    public var folder: String?
    public var addedAt: Date?

    public var id: String { (folder ?? "") + "\n" + url.absoluteString }

    public init(url: URL, title: String, folder: String? = nil, addedAt: Date? = nil) {
        self.url = url
        self.title = title
        self.folder = folder
        self.addedAt = addedAt
    }
}

/// What a profile keeps besides its open tabs.
public struct ProfileLibrary: Codable, Sendable, Equatable {
    public static let maxFavorites = 12
    public static let maxBookmarks = 20_000

    public private(set) var favorites: [Favorite] = []
    public private(set) var bookmarks: [Bookmark] = []

    public init(favorites: [Favorite] = [], bookmarks: [Bookmark] = []) {
        self.favorites = Array(favorites.prefix(Self.maxFavorites))
        addBookmarks(bookmarks)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(favorites: (try? c.decodeIfPresent([Favorite].self, forKey: .favorites)) ?? [],
                  bookmarks: (try? c.decodeIfPresent([Bookmark].self, forKey: .bookmarks)) ?? [])
    }

    /// Adds bookmarks in order, skipping any already there (same folder and address).
    public mutating func addBookmarks(_ new: [Bookmark]) {
        var known = Set(bookmarks.map(\.id))
        for bookmark in new where bookmarks.count < Self.maxBookmarks && known.insert(bookmark.id).inserted {
            bookmarks.append(bookmark)
        }
    }

    /// Bookmarks whose title, address or folder contain the text; all of them for empty text.
    public func searchBookmarks(_ query: String, limit: Int = 50) -> [Bookmark] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return Array(bookmarks.prefix(limit)) }
        let matches = { (field: String) in field.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        return Array(bookmarks.lazy.filter { bookmark in
            matches(bookmark.title) || matches(bookmark.url.absoluteString) || matches(bookmark.folder ?? "")
        }.prefix(limit))
    }

    public func isFavorite(_ url: URL?) -> Bool { favorites.contains { $0.matches(url) } }

    /// The grid holds `maxFavorites`; adding another needs one removed first.
    public var isFavoritesFull: Bool { favorites.count >= Self.maxFavorites }
    public static let favoritesFullMessage = "Favorites are full: they hold \(maxFavorites). Remove one to add this site."

    /// The favorites' sites, for checking many tabs at once (every sidebar row): one hash lookup
    /// per tab instead of a scan of the tabs and the favorites.
    public var favoriteSites: FavoriteSites { FavoriteSites(keys: Set(favorites.compactMap { Favorite.siteKey($0.url) })) }

    /// Adds a site unless it's already there or the grid is full. Returns whether it was added.
    /// With `tab`, the favorite owns that tab: it leaves the tab list and lives in the tile.
    @discardableResult
    public mutating func addFavorite(url: URL, title: String, tab: Tab.ID? = nil, id: Favorite.ID = UUID()) -> Bool {
        guard favorites.count < Self.maxFavorites, !isFavorite(url), Favorite.siteKey(url) != nil else { return false }
        if let tab { unbind(tab) }
        favorites.append(Favorite(id: id, url: url, title: title, tabID: tab))
        return true
    }

    public mutating func removeFavorite(_ id: Favorite.ID) {
        favorites.removeAll { $0.id == id }
    }

    public mutating func moveFavorite(_ id: Favorite.ID, to destination: Int) {
        guard let from = favorites.firstIndex(where: { $0.id == id }) else { return }
        let favorite = favorites.remove(at: from)
        favorites.insert(favorite, at: min(max(destination, 0), favorites.endIndex))
    }

    /// Moves a favorite to a new position, by id, or by moving it before another favorite.
    public mutating func moveFavorite(_ id: Favorite.ID, before other: Favorite.ID?) {
        guard id != other, let from = favorites.firstIndex(where: { $0.id == id }) else { return }
        let favorite = favorites.remove(at: from)
        let to = other.flatMap { o in favorites.firstIndex { $0.id == o } } ?? favorites.endIndex
        favorites.insert(favorite, at: to)
    }

    // MARK: Favorite tabs

    /// The favorite that owns a tab, if any.
    public func favorite(owning tab: Tab.ID) -> Favorite? { favorites.first { $0.tabID == tab } }

    /// The tabs the tab list shows: every tab except those a favorite owns.
    public func listedTabs(in list: TabList) -> [Tab] {
        let owned = Set(favorites.compactMap(\.tabID))
        return list.tabs.filter { !owned.contains($0.id) }
    }

    /// Makes `tab` the favorite's own tab. A tab belongs to one favorite at most.
    public mutating func bind(_ id: Favorite.ID, to tab: Tab.ID) {
        unbind(tab)
        guard let i = favorites.firstIndex(where: { $0.id == id }) else { return }
        favorites[i].tabID = tab
    }

    /// Frees a tab from its favorite, for example when it closes.
    public mutating func unbind(_ tab: Tab.ID) {
        for i in favorites.indices where favorites[i].tabID == tab { favorites[i].tabID = nil }
    }

    /// Forgets tabs that are gone, so a stale id never hides a new tab.
    public mutating func dropMissingTabs(in list: TabList) {
        for i in favorites.indices {
            if let tab = favorites[i].tabID, list.tab(tab) == nil { favorites[i].tabID = nil }
        }
    }

    /// What clicking a favorite does: go to its tab, take over an open tab on the same site, or open one.
    /// Clicking the favorite you're on after its tab wandered off takes it back to the saved page.
    /// Never two tabs for one favorite.
    public func opening(_ id: Favorite.ID, in list: TabList) -> FavoriteOpening? {
        guard let favorite = favorites.first(where: { $0.id == id }) else { return nil }
        if let tab = favorite.tabID, let open = list.tab(tab) {
            return tab == list.selectedID && favorite.hasWandered(open.url) ? .goHome(tab) : .select(tab)
        }
        let owned = Set(favorites.compactMap(\.tabID))
        // A pinned tab keeps its place above the line.
        let candidates = list.tabs.filter { favorite.matches($0.url) && !owned.contains($0.id) && !$0.isPinned }
        if let open = candidates.max(by: { $0.lastActiveAt < $1.lastActiveAt }) { return .adopt(open.id) }
        return .open(favorite.url)
    }

    /// What `favorites.resetToSaved` does: like a click, but the favorite's tab always ends on the
    /// saved page, even when you weren't on it.
    public func resetting(_ id: Favorite.ID, in list: TabList) -> FavoriteOpening? {
        guard let favorite = favorites.first(where: { $0.id == id }) else { return nil }
        let click = opening(id, in: list)
        switch click {
        case .select(let tab), .adopt(let tab):
            return favorite.hasWandered(list.tab(tab)?.url) ? .goHome(tab) : click
        default:
            return click
        }
    }

    /// Whether the favorite's tile shows as the current page.
    public func isShowing(_ favorite: Favorite, selected: Tab?) -> Bool {
        guard let selected else { return false }
        if let tab = favorite.tabID { return tab == selected.id }
        return favorite.matches(selected.url) && self.favorite(owning: selected.id) == nil
    }
}

public enum FavoriteOpening: Equatable, Sendable {
    /// The favorite's own tab is open: switch to it.
    case select(Tab.ID)
    /// A tab on that site is open: it becomes the favorite's tab.
    case adopt(Tab.ID)
    /// Nothing is open: open the site in a new tab owned by the favorite.
    case open(URL)
    /// The tab wandered off: it becomes (or stays) the favorite's tab, is selected and loads the saved page.
    case goHome(Tab.ID)
}
