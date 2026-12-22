import BrowserCore
import Foundation

/// Pinned tabs, as in Arc: above the line at the top of the sidebar, never archived, and closing
/// one takes it back to its page (`tabs.pin`, `tabs.unpin`). See docs/features/pinned-tabs.md.
extension BrowserModel {
    /// The pinned tabs above the line, top to bottom.
    var pinnedTabs: [Tab] { session.listedTabs.filter(\.isPinned) }
    /// The everyday tabs below the line, with their folders.
    var unpinnedTabs: [Tab] { session.listedTabs.filter { !$0.isPinned } }
    /// The rows below the line, top to bottom: folders grouped, collapsed folders' tabs left out.
    var unpinnedSidebarTabIDs: [Tab.ID] { tabs.sidebarLayout(for: unpinnedTabs).tabs.map(\.id) }

    /// `tabs.pin`, `tabs.unpin` and `tabs.cleanUp`.
    func runPinCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        if invocation.id == .tabsCleanUp { return try cleanUp() }
        let id = try invocation.string("id").map(tabID) ?? requireSelected()
        switch invocation.id {
        case .tabsPin:
            guard session.library.favorite(owning: id) == nil else { throw CommandError.unavailable("Favorites already keep their place.") }
            let wasPinned = tabs.tab(id)?.isPinned == true
            guard session.pin(id, at: invocation.integer("position"), folder: invocation.string("folder")) else { throw CommandError.unavailable("The tab has no page to pin yet.") }
            if !wasPinned { return CommandResult(String(localized: "Tab pinned. Closing it takes it back to this page.")) }
        case .tabsUnpin:
            guard session.unpin(id) else { throw CommandError.unavailable("The tab isn't pinned.") }
        default:
            break
        }
        return CommandResult()
    }

    /// Clean Up, like Arc's: closes every tab below the line as one step, so ⌘Z brings them all back.
    /// Pinned tabs, favorites' tabs and the tabs agents work in stay.
    private func cleanUp() throws -> CommandResult {
        let closing = TabList.cleanUpIDs(in: session.listedTabs, keeping: agentTabs)
        guard !closing.isEmpty else { throw CommandError.unavailable("There are no tabs to clean up.") }
        return closeTabs(closing)
    }
}

extension BrowserModel {
    static let pinnedTabCommands = [
        CommandRunner([.tabsPin, .tabsUnpin, .tabsCleanUp]) { model, invocation, _ in try model.runPinCommand(invocation) },
    ]
}
