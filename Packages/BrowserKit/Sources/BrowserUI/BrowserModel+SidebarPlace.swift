import BrowserCore
import Foundation

/// `tabs.place`: a tab or a favorite goes to an exact place in the sidebar, in any of its groups.
/// Dragging runs it. The rules live in `SidebarPlace.swift` (BrowserCore).
extension BrowserModel {
    static let sidebarPlaceCommands = [
        CommandRunner([.tabsPlace]) { model, invocation, _ in try model.placeInSidebar(invocation) },
    ]

    private func placeInSidebar(_ invocation: CommandInvocation) throws -> CommandResult {
        let raw = invocation.string("section") ?? ""
        guard let section = SidebarSection(rawValue: raw) else { throw CommandError.invalidValue("section", raw) }
        let content = SidebarContent(tabs: session.tabs, library: session.library)
        let id = try sidebarID(invocation.string("id") ?? "", in: content)
        let before = try invocation.string("before").map { try sidebarID($0, in: content) }
        guard !session.isEphemeral || section != .favorites else { throw CommandError.unavailable("Private windows can't add favorites.") }
        guard session.place(id, at: SidebarPlace(section, folder: TabFolder.name(invocation.string("folder")), before: before)) else {
            if section == .favorites, session.library.isFavoritesFull { throw CommandError.unavailable(ProfileLibrary.favoritesFullMessage) }
            throw CommandError.unavailable(section == .favorites ? "The site is already in favorites, or the tab has no page yet." : "The tab has no page to pin yet.")
        }
        return CommandResult()
    }

    private func sidebarID(_ raw: String, in content: SidebarContent) throws -> UUID {
        guard let id = UUID(uuidString: raw), content.favorite(id) != nil || content.tabs.tab(id) != nil else {
            throw CommandError.invalidValue("tab or favorite id", raw)
        }
        return id
    }
}
