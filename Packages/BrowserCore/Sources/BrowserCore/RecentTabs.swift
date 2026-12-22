import Foundation

/// ⌃Tab: walks the tabs from the most recently used, as ⌘Tab walks apps. While ⌃ is held each
/// press moves the pick; letting go of ⌃ switches to it. A quick tap goes back to the tab before.
public struct RecentTabSwitch: Equatable, Sendable {
    /// The tabs when the switch started, most recent first: the current tab, the one before it, and so on.
    public let order: [Tab.ID]
    /// Where the pick is in `order`.
    public private(set) var index = 0

    /// Starts one `step` away from the current tab: 1 is the tab used before it, -1 the one used
    /// least recently. Nil with fewer than two tabs.
    public init?(order: [Tab.ID], step: Int) {
        guard order.count > 1 else { return nil }
        self.order = order
        move(by: step)
    }

    /// Moves the pick, wrapping around at both ends.
    public mutating func move(by step: Int) {
        let count = order.count
        index = ((index + step) % count + count) % count
    }

    /// The tab that letting go of ⌃ switches to.
    public var picked: Tab.ID { order[index] }

    /// The positions in `order` to show when only `limit` rows fit: a run that keeps the pick in view.
    public func visibleRange(limit: Int) -> Range<Int> {
        guard limit > 0 else { return 0..<0 }
        guard order.count > limit else { return order.indices }
        let start = min(max(index - limit / 2, 0), order.count - limit)
        return start..<(start + limit)
    }
}
