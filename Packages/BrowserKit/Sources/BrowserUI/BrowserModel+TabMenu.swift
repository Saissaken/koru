import AppKit
import BrowserCore
import FeatureKit
import Foundation

/// The tab context menu's commands. Each takes a tab `id`, or works on the selected tab, so the
/// menu, the command bar, a shortcut and the `koru` CLI all do the same thing.
extension BrowserModel {
    func runTabMenu(_ invocation: CommandInvocation, from source: CommandSource) throws -> CommandResult {
        let id = try invocation.string("id").map(tabID) ?? requireSelected()
        switch invocation.id {
        case .tabsCopyLink:
            guard let address = tabs.tab(id)?.url else { throw CommandError.unavailable("No page is open.") }
            // A page can add tracking parameters after it loads; they don't go with the copy.
            let permissions = session.permissions
            let url = LinkTracking.stripped(address) { permissions.decision(.cleanLinks, for: $0) } ?? address
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.absoluteString, forType: .string)
            if !source.isAgent { showToast(String(localized: "Link Copied"), symbol: "link") }
            return CommandResult(url.absoluteString)
        case .tabsDuplicate:
            return try duplicateTab(id)
        case .tabsCloseOthers:
            let others = TabMenu.others(than: id, in: unpinnedSidebarTabIDs)
            guard !others.isEmpty else { throw CommandError.unavailable("There are no other tabs.") }
            select(id)
            return closeTabs(others)
        case .tabsCloseBelow:
            let below = TabMenu.below(id, in: unpinnedSidebarTabIDs)
            guard !below.isEmpty else { throw CommandError.unavailable("No tabs are below this one.") }
            return closeTabs(below)
        case .tabsRename:
            return try renameTab(id, to: invocation.string("title"))
        case .favoritesToggle:
            // A full grid used to ignore the click; now it says why.
            if !isFavorite(id), session.library.isFavoritesFull {
                throw CommandError.unavailable(ProfileLibrary.favoritesFullMessage)
            }
            toggleFavorite(id)
        default:
            break
        }
        return CommandResult()
    }

    /// With a name, keeps it as the tab's title. Without one, edits the name in the sidebar's row,
    /// showing the sidebar if it was hidden.
    private func renameTab(_ id: Tab.ID, to name: String?) throws -> CommandResult {
        guard let name else {
            // A favorite's tab has no row to edit: its tile shows the favorite's own name.
            guard listedTabs.contains(where: { $0.id == id }) else {
                throw CommandError.unavailable("Favorites keep their own names.")
            }
            commandBar = nil
            if !settings.isSidebarVisible { settings.isSidebarVisible = true }
            renamingTabID = id
            return CommandResult()
        }
        renamingTabID = nil
        session.rename(id, to: name)
        return CommandResult(tabs.tab(id)?.displayTitle ?? "")
    }

    /// Ends editing a tab's name without changing it (Escape).
    func endRenamingTab() { renamingTabID = nil }

    /// Opens the tab's page again right below it and switches to the copy.
    private func duplicateTab(_ id: Tab.ID) throws -> CommandResult {
        guard let tab = tabs.tab(id), let copy = TabMenu.duplicate(of: tab) else {
            throw CommandError.unavailable("The tab has no page to duplicate.")
        }
        commandBar = nil
        let session = session
        let opened = session.tabs.open(copy, after: id)
        // Start loading now, not when the window next lays out the new tab.
        _ = session.page(for: opened)
        session.scheduleSave()
        return try .json(tabInfos(of: session).first { $0.id == opened })
    }

    /// Closes several tabs as one step: ⌘Z (Edit › Undo Close Tabs) brings them all back where
    /// they were, ⇧⌘T one at a time, newest first.
    func closeTabs(_ ids: [Tab.ID]) -> CommandResult {
        let session = session
        let selected = tabs.selectedID
        var closed: [ClosedTab] = []
        for id in ids {
            // A card about this tab has nothing left to show: stop its work too.
            if let card = featureCard, card.tabID == id { card.onClose?() }
            // A pinned tab stays, back on its page.
            if session.leavePinned(id) { continue }
            if let tab = session.closeRemembering(id) { closed.append(tab) }
        }
        if !closed.isEmpty, let undoManager {
            undoManager.registerUndo(withTarget: session) { target in
                MainActor.assumeIsolated {
                    // Every tab comes back, even past the 25 that ⇧⌘T keeps.
                    target.restoreClosed(closed)
                    if let selected { target.tabs.select(selected) }
                }
            }
            undoManager.setActionName(String(localized: "Close Tabs"))
        }
        return CommandResult(String(localized: "Closed \(closed.count) tabs."))
    }
}

extension BrowserModel {
    static let tabMenuCommands = [
        CommandRunner([.tabsCopyLink, .tabsDuplicate, .tabsCloseOthers, .tabsCloseBelow, .tabsRename, .favoritesToggle]) { model, invocation, source in try model.runTabMenu(invocation, from: source) },
    ]
}
