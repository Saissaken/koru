import Foundation

/// Two to four tabs side by side, left to right, each with its share of the page's width.
public struct TabSplit: Codable, Sendable, Equatable {
    public static let maxTabs = 4

    /// The tabs, left to right. Two to four, never the same tab twice.
    public private(set) var ids: [Tab.ID]
    /// Each tab's share of the page's width, left to right. They add up to 1.
    public private(set) var widths: [Double]
    /// Scrolling one tab scrolls the others to the same place, by fraction of the page's height
    /// (`split.syncScroll`). Off in a new split.
    public var syncsScroll = false

    /// Two tabs; `fraction` is the left one's share.
    public init(leading: Tab.ID, trailing: Tab.ID, fraction: Double = 0.5) {
        ids = [leading, trailing]
        let left = fraction.isFinite ? fraction : 0.5
        widths = [left, 1 - left]
        normalize()
    }

    /// Nil unless there are two to four different tabs. Widths that don't fit are evened out.
    public init?(ids: [Tab.ID], widths: [Double]? = nil) {
        guard (2...Self.maxTabs).contains(ids.count), Set(ids).count == ids.count else { return nil }
        self.ids = ids
        self.widths = widths ?? []
        normalize()
    }

    public var leading: Tab.ID { ids[0] }
    public var trailing: Tab.ID { ids[ids.count - 1] }
    public var count: Int { ids.count }
    public var isFull: Bool { ids.count >= Self.maxTabs }

    /// The narrowest a tab may get: 20 % beside one other tab, 10 % in four.
    public var minWidth: Double { 0.4 / Double(ids.count) }

    public func contains(_ id: Tab.ID) -> Bool { ids.contains(id) }
    public func index(of id: Tab.ID) -> Int? { ids.firstIndex(of: id) }

    /// The tab after `id`, going around: the other side with two tabs.
    public func other(than id: Tab.ID) -> Tab.ID? {
        guard let i = index(of: id) else { return nil }
        return ids[(i + 1) % ids.count]
    }

    /// Where divider `divider` sits across the page, 0 to 1. Divider 1 is between the first two tabs.
    public func position(ofDivider divider: Int) -> Double? {
        guard (1..<ids.count).contains(divider) else { return nil }
        return widths[..<divider].reduce(0, +)
    }

    /// The divider a keyboard resize moves for the tab at `index`: its right edge, or its left
    /// edge for the last tab. Nil for an index outside the split.
    public func divider(besideTabAt index: Int) -> Int? {
        guard ids.indices.contains(index) else { return nil }
        return min(index + 1, ids.count - 1)
    }

    /// Where divider `divider` would make the two tabs beside it the same width: the middle of the
    /// page with two tabs.
    public func balancedPosition(ofDivider divider: Int) -> Double? {
        guard (1..<ids.count).contains(divider) else { return nil }
        let left = widths[..<(divider - 1)].reduce(0, +)
        return left + (widths[divider - 1] + widths[divider]) / 2
    }

    /// True when moving divider `divider` to `target` reaches or passes its balanced position from
    /// one side: where a drag gives a haptic tick. Moving away from that place doesn't count.
    public func reachesBalance(movingDivider divider: Int, to target: Double) -> Bool {
        guard let from = position(ofDivider: divider), let mark = balancedPosition(ofDivider: divider) else { return false }
        var moved = self
        guard moved.moveDivider(divider, to: target), let to = moved.position(ofDivider: divider) else { return false }
        let tolerance = 1e-9
        if abs(from - mark) < tolerance { return false }
        return from < mark ? to >= mark - tolerance : to <= mark + tolerance
    }

    // MARK: Changing it

    /// Puts `id` at `index` (default: on the right). It gets an even share; the others shrink in step.
    @discardableResult
    public mutating func insert(_ id: Tab.ID, at index: Int? = nil) -> Bool {
        guard !isFull, !contains(id) else { return false }
        let position = min(max(index ?? ids.count, 0), ids.count)
        let share = 1 / Double(ids.count + 1)
        widths = widths.map { $0 * (1 - share) }
        ids.insert(id, at: position)
        widths.insert(share, at: position)
        normalize()
        return true
    }

    /// Takes `id` out; its width goes to the tab on its left (or right, for the first). Nil when
    /// one tab would be left, which is no split.
    public func removing(_ id: Tab.ID) -> TabSplit? {
        guard let i = index(of: id) else { return self }
        guard ids.count > 2 else { return nil }
        var copy = self
        let width = copy.widths.remove(at: i)
        copy.ids.remove(at: i)
        copy.widths[max(i - 1, 0)] += width
        copy.normalize()
        return copy
    }

    /// The same tabs right to left.
    public func reversed() -> TabSplit {
        var copy = self
        copy.ids.reverse()
        copy.widths.reverse()
        return copy
    }

    /// Moves divider `divider` to `position` across the page (0 to 1). Only the two tabs beside it
    /// change, and neither gets narrower than `minWidth`.
    @discardableResult
    public mutating func moveDivider(_ divider: Int, to position: Double) -> Bool {
        guard (1..<ids.count).contains(divider), position.isFinite else { return false }
        let left = widths[..<(divider - 1)].reduce(0, +)
        let right = left + widths[divider - 1] + widths[divider]
        let clamped = min(max(position, left + minWidth), right - minWidth)
        widths[divider - 1] = clamped - left
        widths[divider] = right - clamped
        return true
    }

    /// Every tab the same width.
    public mutating func equalize() {
        widths = Array(repeating: 1 / Double(ids.count), count: ids.count)
    }

    /// Makes the widths add up to 1 with none under `minWidth`; evens them out when they can't.
    private mutating func normalize() {
        guard widths.count == ids.count, widths.allSatisfy({ $0.isFinite && $0 > 0 }) else { return equalize() }
        let total = widths.reduce(0, +)
        if abs(total - 1) > 1e-9 { widths = widths.map { $0 / total } }
        let floor = minWidth
        let short = widths.filter { $0 < floor }
        guard !short.isEmpty else { return }
        // Lift the narrow ones to the floor and take it from the others, in proportion.
        let needed = short.reduce(0) { $0 + floor - $1 }
        let spare = widths.filter { $0 > floor }.reduce(0) { $0 + $1 - floor }
        guard spare > needed else { return equalize() }
        widths = widths.map { $0 < floor ? floor : $0 - ($0 - floor) / spare * needed }
    }

    // MARK: Saving

    private enum CodingKeys: String, CodingKey { case ids, widths, syncsScroll, leading, trailing, fraction }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let ids = try c.decodeIfPresent([Tab.ID].self, forKey: .ids) {
            guard let split = TabSplit(ids: ids, widths: try c.decodeIfPresent([Double].self, forKey: .widths)) else {
                throw DecodingError.dataCorruptedError(forKey: .ids, in: c, debugDescription: "A split holds two to four different tabs.")
            }
            self = split
        } else {
            // Saved before splits held more than two tabs.
            let leading = try c.decode(Tab.ID.self, forKey: .leading)
            let trailing = try c.decode(Tab.ID.self, forKey: .trailing)
            guard leading != trailing else {
                throw DecodingError.dataCorruptedError(forKey: .trailing, in: c, debugDescription: "A tab beside itself.")
            }
            self.init(leading: leading, trailing: trailing, fraction: try c.decodeIfPresent(Double.self, forKey: .fraction) ?? 0.5)
        }
        syncsScroll = try c.decodeIfPresent(Bool.self, forKey: .syncsScroll) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ids, forKey: .ids)
        try c.encode(widths, forKey: .widths)
        if syncsScroll { try c.encode(syncsScroll, forKey: .syncsScroll) }
    }
}
