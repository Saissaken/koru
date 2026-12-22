import Foundation

/// Decides which tabs to put to sleep: their web view is released and rebuilt when you come back.
public enum Hibernation {
    public static let choices: [Int] = [0, 5, 15, 30, 60]
    /// Most tabs a profile keeps awake. Past it, the least recently used ones sleep first, so
    /// opening many tabs at once doesn't keep a web content process alive for each.
    public static let maxAwakeTabs = 30
    /// Under a memory warning, tabs unused for this long sleep too.
    public static let warningIdleTime: TimeInterval = 60

    /// How short the Mac is on memory, as macOS reports it.
    public enum Pressure: Sendable {
        case normal
        /// Sleep tabs idle for a minute.
        case warning
        /// Sleep every tab that isn't on screen or protected.
        case critical
    }

    /// - Parameters:
    ///   - awake: tabs that currently have a live page.
    ///   - protected: tabs that must stay awake, like ones playing sound.
    ///   - minutes: idle time before sleeping; 0 turns hibernation off, under pressure too.
    ///   - keepSelected: false for profiles not on screen, whose selected tab (and the tab beside it
    ///     in a split) can sleep too.
    ///   - pressure: what macOS last said about memory.
    ///   - maxAwake: most tabs left awake, counting protected and on-screen ones.
    /// - Returns: the tabs to sleep, in tab order.
    public static func tabsToHibernate(
        in tabs: TabList,
        awake: Set<Tab.ID>,
        protected: Set<Tab.ID> = [],
        after minutes: Int,
        keepSelected: Bool = true,
        pressure: Pressure = .normal,
        maxAwake: Int = maxAwakeTabs,
        now: Date = Date()
    ) -> [Tab.ID] {
        guard minutes > 0 else { return [] }
        let cutoff: Date
        switch pressure {
        case .normal: cutoff = now.addingTimeInterval(-Double(minutes) * 60)
        case .warning: cutoff = now.addingTimeInterval(-min(Double(minutes) * 60, warningIdleTime))
        case .critical: cutoff = .distantFuture
        }
        let onScreen = keepSelected ? tabs.visibleInEveryWindow : []
        let candidates = tabs.tabs.filter { awake.contains($0.id) && !onScreen.contains($0.id) && !protected.contains($0.id) }
        var chosen = Set(candidates.filter { $0.lastActiveAt < cutoff }.map(\.id))
        let stillAwake = tabs.tabs.reduce(0) { $0 + (awake.contains($1.id) ? 1 : 0) } - chosen.count
        if stillAwake > maxAwake {
            let oldestFirst = candidates.filter { !chosen.contains($0.id) }.sorted { $0.lastActiveAt < $1.lastActiveAt }
            chosen.formUnion(oldestFirst.prefix(stillAwake - maxAwake).map(\.id))
        }
        return tabs.tabs.filter { chosen.contains($0.id) }.map(\.id)
    }
}
