import Foundation

/// A site in the favorites grid above the tabs.
public struct Favorite: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var url: URL
    public var title: String

    public init(id: UUID = UUID(), url: URL, title: String) {
        self.id = id
        self.url = url
        self.title = title
    }

    /// Whether a tab is showing this favorite's site: same host, ignoring "www.".
    public func matches(_ tabURL: URL?) -> Bool {
        guard let a = Self.siteKey(url), let b = tabURL.flatMap(Self.siteKey) else { return false }
        return a == b
    }

    static func siteKey(_ url: URL) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// What a profile keeps besides its open tabs.
public struct ProfileLibrary: Codable, Sendable, Equatable {
    public static let maxFavorites = 12

    public private(set) var favorites: [Favorite] = []

    public init(favorites: [Favorite] = []) {
        self.favorites = Array(favorites.prefix(Self.maxFavorites))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(favorites: (try? c.decodeIfPresent([Favorite].self, forKey: .favorites)) ?? [])
    }

    public func isFavorite(_ url: URL?) -> Bool { favorites.contains { $0.matches(url) } }

    /// Adds a site unless it's already there or the grid is full. Returns whether it was added.
    @discardableResult
    public mutating func addFavorite(url: URL, title: String) -> Bool {
        guard favorites.count < Self.maxFavorites, !isFavorite(url), Favorite.siteKey(url) != nil else { return false }
        favorites.append(Favorite(url: url, title: title))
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
}
