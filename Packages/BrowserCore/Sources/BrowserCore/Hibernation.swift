import Foundation

/// Decides which tabs to put to sleep: their web view is released and rebuilt when you come back.
public enum Hibernation {
    public static let choices: [Int] = [0, 5, 15, 30, 60]

    /// - Parameters:
    ///   - awake: tabs that currently have a live page.
    ///   - protected: tabs that must stay awake, like ones playing sound.
    ///   - minutes: idle time before sleeping; 0 turns hibernation off.
    ///   - keepSelected: false for profiles not on screen, whose selected tab (and the tab beside it
    ///     in a split) can sleep too.
    public static func tabsToHibernate(
        in tabs: TabList,
        awake: Set<Tab.ID>,
        protected: Set<Tab.ID> = [],
        after minutes: Int,
        keepSelected: Bool = true,
        now: Date = Date()
    ) -> [Tab.ID] {
        guard minutes > 0 else { return [] }
        let cutoff = now.addingTimeInterval(-Double(minutes) * 60)
        let onScreen = keepSelected ? Set(tabs.visibleIDs) : []
        return tabs.tabs
            .filter { awake.contains($0.id) && !onScreen.contains($0.id) && !protected.contains($0.id) && $0.lastActiveAt < cutoff }
            .map(\.id)
    }
}
