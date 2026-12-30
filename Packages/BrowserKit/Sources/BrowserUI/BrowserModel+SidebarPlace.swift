import BrowserCore
import Foundation

/// `tabs.place` and `folders.place`: a tab, a favorite or a folder goes to an exact place in the sidebar.
/// Dragging runs it. The rules live in `SidebarPlace.swift` (BrowserCore).
extension BrowserModel {
    static let sidebarPlaceCommands = [
        CommandRunner([.tabsPlace]) { model, invocation, _ in try model.placeInSidebar(invocation) },
        CommandRunner([.foldersPlace]) { model, invocation, _ in try model.placeFolderInSidebar(invocation) },
    ]

    private func placeInSidebar(_ invocation: CommandInvocation) throws -> CommandResult {
        let content = SidebarContent(tabs: session.tabs, library: session.library)
        let place = try sidebarPlace(invocation, in: content)
        let section = place.section
        let id = try sidebarID(invocation.string("id") ?? "", in: content)
        guard !session.isEphemeral || section != .favorites else { throw CommandError.unavailable("Private windows can't add favorites.") }
        guard session.place(.tab(id), at: place) else {
            if section == .favorites, session.library.isFavoritesFull { throw CommandError.unavailable(ProfileLibrary.favoritesFullMessage) }
            throw CommandError.unavailable(section == .favorites ? "The site is already in favorites, or the tab has no page yet." : "The tab has no page to pin yet.")
        }
        return CommandResult()
    }

    private func placeFolderInSidebar(_ invocation: CommandInvocation) throws -> CommandResult {
        let place = try sidebarPlace(invocation, in: SidebarContent(tabs: session.tabs, library: session.library))
        let name = invocation.string("name") ?? ""
        guard session.tabs.folder(named: name) != nil else { throw CommandError.invalidValue("folder name", name) }
        guard session.place(.folder(name), at: place) else { throw CommandError.unavailable("The folder can't go there.") }
        return CommandResult()
    }

    private func sidebarPlace(_ invocation: CommandInvocation, in content: SidebarContent) throws -> SidebarPlace {
        let raw = invocation.string("section") ?? ""
        guard let section = SidebarSection(rawValue: raw) else { throw CommandError.invalidValue("section", raw) }
        let folder = TabFolder.name(invocation.string("folder"))
        let before = try invocation.string("before").map { try sidebarID($0, in: content) }
        return SidebarPlace(section, folder: folder, before: before, beforeFolder: TabFolder.name(invocation.string("beforeFolder")))
    }

    private func sidebarID(_ raw: String, in content: SidebarContent) throws -> UUID {
        guard let id = UUID(uuidString: raw), content.favorite(id) != nil || content.tabs.tab(id) != nil else {
            throw CommandError.invalidValue("tab or favorite id", raw)
        }
        return id
    }
}
