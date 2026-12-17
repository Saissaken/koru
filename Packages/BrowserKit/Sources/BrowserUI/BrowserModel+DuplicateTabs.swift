import BrowserCore
import Foundation

/// One page, one tab: opening a page that's already open goes to its tab, and Close Duplicate
/// Tabs keeps one tab of each page (`tabs.closeDuplicates`). See docs/features/duplicate-tabs.md.
extension BrowserModel {
    /// Selects the open tab showing `url`, if one does. False: open it as usual.
    func selectOpenTab(showing url: URL) -> Bool {
        guard let id = tabs.openTab(showing: url) else { return false }
        select(id)
        return true
    }

    /// Closes every tab showing a page another tab already shows, as one step for ⌘Z.
    func closeDuplicateTabs() throws -> CommandResult {
        let kept = agent.tabs.union(agent.sharedTabs).union(agent.focusedTabs)
        let closing = tabs.duplicateIDs(in: listedTabs, keeping: kept)
        guard !closing.isEmpty else { throw CommandError.unavailable("No page is open twice.") }
        return closeTabs(closing)
    }
}
