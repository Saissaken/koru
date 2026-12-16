import BrowserCore
import Foundation

/// Tab keys: ⌘1–⌘9 and ⌥⌘↓ / ⌥⌘↑ in the sidebar's order, ⌃Tab / ⌃⇧Tab in the order tabs were used.
extension BrowserModel {
    /// The next or previous tab in the sidebar's list. Tabs a favorite holds aren't in it.
    func selectListedTab(offset: Int) {
        session.tabs.selectAdjacent(offset: offset, in: listedTabs.map(\.id))
        session.scheduleSave()
    }

    /// The tab at a 0-based position in the sidebar's list; 8 or more is the last one.
    func selectListedTab(position: Int) {
        session.tabs.select(position: position, in: listedTabs.map(\.id))
        session.scheduleSave()
    }

    /// ⌃Tab (`step` 1) and ⌃⇧Tab (`step` -1). While the window holds ⌃, each press moves the pick
    /// and `endRecentSwitch` switches to it; otherwise (menus, ⌘T, the CLI) it switches right away.
    func switchToRecentTab(step: Int) throws {
        if var current = recentSwitch {
            current.move(by: step)
            recentSwitch = current
            return
        }
        guard let start = RecentTabSwitch(order: tabs.recentlyUsedIDs, step: step) else {
            throw CommandError.unavailable("Open a second tab first.")
        }
        guard holdsRecentSwitch else {
            select(start.picked)
            return
        }
        recentSwitch = start
        recentSwitchTask?.cancel()
        recentSwitchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self, self.recentSwitch != nil else { return }
            self.isRecentSwitchShown = true
        }
    }

    /// The window calls this when a recent-tab key goes down with ⌃ (or another modifier) held.
    func beginRecentSwitch() { holdsRecentSwitch = true }

    /// ⌃ was let go: switches to the picked tab. With `commit` false (Escape), stays on the current tab.
    func endRecentSwitch(commit: Bool = true) {
        holdsRecentSwitch = false
        recentSwitchTask?.cancel()
        recentSwitchTask = nil
        isRecentSwitchShown = false
        guard let current = recentSwitch else { return }
        recentSwitch = nil
        if commit, tabs.tab(current.picked) != nil { select(current.picked) }
    }
}
