import BrowserCore
import Foundation

/// One page, one tab: opening a page that's already open goes to its tab, and Close Duplicate
/// Tabs keeps one tab of each page (`tabs.closeDuplicates`). See docs/features/duplicate-tabs.md.
extension BrowserModel {
    /// Selects the open tab showing `url`, if one does. False: open it as usual. A site a profile
    /// rule sends elsewhere opens there, and tabs agents work in are left to them.
    func selectOpenTab(showing url: URL) -> Bool {
        guard ruleProfile(for: url) == nil, let id = tabs.openTab(showing: url, excluding: agentTabs) else { return false }
        select(id)
        return true
    }

    /// Closes every tab showing a page another tab already shows, as one step for ⌘Z.
    func closeDuplicateTabs() throws -> CommandResult {
        let closing = tabs.duplicateIDs(in: session.listedTabs, keeping: agentTabs)
        guard !closing.isEmpty else { throw CommandError.unavailable("No page is open twice.") }
        return closeTabs(closing)
    }

    /// Tabs agents opened, were given or are looking at.
    var agentTabs: Set<Tab.ID> { agents.activity.tabs.union(agents.activity.sharedTabs).union(agents.activity.focusedTabs) }
}
