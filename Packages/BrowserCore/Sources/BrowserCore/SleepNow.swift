import Foundation

/// Which tabs `tabs.sleep` and `tabs.sleepOthers` put to sleep right away, and where the window
/// goes when the tab on screen is the one going to sleep. See docs/features/sleep-tabs.md.
public enum SleepNow {
    /// Every awake tab but `kept`, the ones on screen and the protected ones, in tab order.
    public static func others(than kept: Tab.ID, in tabs: TabList, awake: Set<Tab.ID>, protected: Set<Tab.ID> = []) -> [Tab.ID] {
        let spared = tabs.visibleInEveryWindow.union(protected).union([kept])
        return tabs.tabs.filter { awake.contains($0.id) && !spared.contains($0.id) }.map(\.id)
    }

    /// What the window does before a tab goes to sleep.
    public enum Before: Equatable, Sendable {
        /// The tab isn't on screen: nothing changes.
        case nothing
        /// The tab is on screen: show this one first, the one used most recently that isn't on
        /// screen, as closing a tab does.
        case show(Tab.ID)
        /// The tab is in the split on screen: the split ends and this tab of it fills the window,
        /// so going back to the split doesn't wake the tab again at once.
        case leaveSplit(show: Tab.ID)
        /// Every tab is on screen, so the tab stays awake.
        case keepAwake
    }

    public static func before(sleeping id: Tab.ID, in tabs: TabList) -> Before {
        let onScreen = Set(tabs.visibleIDs)
        guard onScreen.contains(id) else { return .nothing }
        if onScreen.count > 1 {
            let partner = id == tabs.selectedID ? tabs.recentlyUsedIDs.first { onScreen.contains($0) && $0 != id } : tabs.selectedID
            return partner.map { .leaveSplit(show: $0) } ?? .keepAwake
        }
        return tabs.recentlyUsedIDs.first { !onScreen.contains($0) }.map(Before.show) ?? .keepAwake
    }
}
