import BrowserCore
import Foundation

/// Favorites and history.
extension BrowserModel {
    static let libraryItemCommands = [
        CommandRunner([.favoritesRemove, .favoritesList, .favoritesOpen, .favoritesResetToSaved, .favoritesMove, .historySearch,
                       .historyClear, .privacyClearWebsiteData]) { model, invocation, _ in
            try await model.runLibraryItemCommand(invocation)
        },
    ]

    private func runLibraryItemCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .favoritesRemove: return try removeFavorite(invocation)
        case .favoritesList:
            return try .json(favorites)
        case .favoritesOpen:
            let id = invocation.string("id")
            guard let favorite = favorites.first(where: { $0.id.uuidString == id }) else {
                throw CommandError.invalidValue("favorite id", id ?? "")
            }
            openFavorite(favorite)
        case .favoritesResetToSaved: try resetFavorite(invocation)
        case .favoritesMove:
            let id = invocation.string("id")
            guard let favorite = favorites.first(where: { $0.id.uuidString == id }) else {
                throw CommandError.invalidValue("favorite id", id ?? "")
            }
            moveFavorite(favorite.id, to: try index(invocation, count: favorites.count))
            return try .json(favorites)
        // History
        case .historySearch:
            let limit = min(max(invocation.integer("limit") ?? 20, 1), 100)
            return try .json(session.loadedHistory().search(invocation.string("query") ?? "", limit: limit))
        case .historyClear:
            return try clearHistory(invocation)
        case .privacyClearWebsiteData:
            return try await clearWebsiteData(site: invocation.string("site"))
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }

    /// `favorites.remove`: the active profile's favorite with the `id` argument; answers the favorites left.
    private func removeFavorite(_ invocation: CommandInvocation) throws -> CommandResult {
        let id = invocation.string("id")
        guard let favorite = favorites.first(where: { $0.id.uuidString == id }) else {
            throw CommandError.invalidValue("favorite id", id ?? "")
        }
        removeFavorite(favorite.id)
        return try .json(favorites)
    }

    /// `favorites.resetToSaved`: the favorite with the `id` argument, or the one owning the current tab.
    private func resetFavorite(_ invocation: CommandInvocation) throws {
        let favorite: Favorite?
        if let id = invocation.string("id") {
            favorite = favorites.first { $0.id.uuidString == id }
            guard favorite != nil else { throw CommandError.invalidValue("favorite id", id) }
        } else {
            favorite = tabs.selectedID.flatMap { session.library.favorite(owning: $0) }
        }
        guard let favorite else { throw CommandError.unavailable("The current tab isn't a favorite.") }
        resetFavorite(favorite)
    }
}
