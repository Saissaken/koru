import BrowserCore
import Foundation

/// Favorites and history.
extension BrowserModel {
    static let libraryItemCommands = [
        CommandRunner([.favoritesRemove, .favoritesList, .favoritesOpen, .favoritesResetToSaved, .favoritesMove, .historySearch,
                       .historyClear, .privacyClearWebsiteData]) { model, invocation, source in
            try await model.runLibraryItemCommand(invocation, model.commandContext(for: source))
        },
    ]

    /// The favorites commands run once for the user and agents: the context gives the profile
    /// (the window's, or the agents' own) (AR-02).
    private func runLibraryItemCommand(_ invocation: CommandInvocation, _ context: CommandContext) async throws -> CommandResult {
        let session = commandSession(context)
        switch invocation.id {
        case .favoritesRemove: return try removeFavorite(invocation)
        case .favoritesList:
            return try .json(session.library.favorites)
        case .favoritesOpen:
            let favorite = try namedFavorite(invocation.string("id"), in: session)
            // An agent's favorite opens in a background tab of its own, like its other tabs.
            if let agentID = context.agent { return try agentOpen(favorite.url.absoluteString, inNewTab: true, as: agentID) }
            openFavorite(favorite)
        case .favoritesResetToSaved: try resetFavorite(invocation)
        case .favoritesMove:
            let favorite = try namedFavorite(invocation.string("id"), in: session)
            session.moveFavorite(favorite.id, to: try index(invocation, count: session.library.favorites.count))
            return try .json(session.library.favorites)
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
        let favorite = try namedFavorite(invocation.string("id"), in: session)
        session.removeFavorite(favorite.id)
        return try .json(session.library.favorites)
    }

    /// The favorite a command names by id, in the profile it works in.
    private func namedFavorite(_ raw: String?, in session: ProfileSession) throws -> Favorite {
        guard let favorite = session.library.favorites.first(where: { $0.id.uuidString == raw }) else {
            throw CommandError.invalidValue("favorite id", raw ?? "")
        }
        return favorite
    }

    /// `favorites.resetToSaved`: the favorite with the `id` argument, or the one owning the current tab.
    private func resetFavorite(_ invocation: CommandInvocation) throws {
        let favorite: Favorite?
        if let id = invocation.string("id") {
            favorite = session.library.favorites.first { $0.id.uuidString == id }
            guard favorite != nil else { throw CommandError.invalidValue("favorite id", id) }
        } else {
            favorite = tabs.selectedID.flatMap { session.library.favorite(owning: $0) }
        }
        guard let favorite else { throw CommandError.unavailable("The current tab isn't a favorite.") }
        resetFavorite(favorite)
    }
}
