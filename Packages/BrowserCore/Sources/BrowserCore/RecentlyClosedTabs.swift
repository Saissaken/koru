import Foundation

/// The tabs ⇧⌘T can bring back, oldest first, saved per profile so they outlive a relaunch.
/// Keeps the last `maxCount`; a private window keeps them in memory only.
public struct RecentlyClosedTabs: Codable, Sendable, Equatable {
    public static let maxCount = 25

    public private(set) var closed: [ClosedTab]

    public init(_ closed: [ClosedTab] = []) {
        self.closed = Array(closed.suffix(Self.maxCount))
    }

    /// Reads a saved list, trimmed to `maxCount` in case it was written with a larger limit.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try container.decode([ClosedTab].self, forKey: .closed))
    }

    public var isEmpty: Bool { closed.isEmpty }

    /// Latest first, for ⌘T and `tabs.recentlyClosed`.
    public var latestFirst: [Tab] { closed.reversed().map(\.tab) }

    public var ids: Set<Tab.ID> { Set(closed.map(\.tab.id)) }

    /// Adds a tab that just closed. The oldest goes past `maxCount`; a tab is listed once.
    public mutating func add(_ tab: ClosedTab) {
        closed.removeAll { $0.tab.id == tab.tab.id }
        closed.append(tab)
        if closed.count > Self.maxCount { closed.removeFirst(closed.count - Self.maxCount) }
    }

    /// Takes out the tab closed most recently, to reopen it.
    public mutating func popLast() -> ClosedTab? { closed.popLast() }

    /// Takes out one tab, to reopen it. Nil if it isn't listed.
    @discardableResult
    public mutating func remove(_ id: Tab.ID) -> ClosedTab? {
        guard let index = closed.lastIndex(where: { $0.tab.id == id }) else { return nil }
        return closed.remove(at: index)
    }

    /// Forgets the tabs of a removed container, so none comes back into a deleted store.
    public mutating func removeAll(inContainer id: TabContainer.ID) {
        closed.removeAll { $0.tab.containerID == id }
    }

    /// Forgets every tab, for clearing history.
    public mutating func removeAll() { closed.removeAll() }

    /// A saved list as it can be used now: tabs already open again and tabs of containers that
    /// no longer exist are dropped.
    public func restorable(openTabs: Set<Tab.ID>, containers: Set<TabContainer.ID>) -> RecentlyClosedTabs {
        RecentlyClosedTabs(closed.filter { entry in
            !openTabs.contains(entry.tab.id) && (entry.tab.containerID.map { containers.contains($0) } ?? true)
        })
    }
}
