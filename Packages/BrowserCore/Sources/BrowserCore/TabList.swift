import Foundation

/// The ordered tabs of a window and which one is selected.
/// Value type with pure mutations, so every rule here is unit tested.
public struct TabList: Codable, Sendable, Equatable {
    public private(set) var tabs: [Tab]
    public private(set) var selectedID: Tab.ID?
    /// Two tabs shown side by side. On screen whenever one of them is selected.
    public private(set) var split: TabSplit?

    public init(tabs: [Tab] = [], selectedID: Tab.ID? = nil) {
        self.tabs = tabs
        self.selectedID = selectedID
        normalizeSelection()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tabs = try container.decodeIfPresent([Tab].self, forKey: .tabs) ?? []
        selectedID = try container.decodeIfPresent(Tab.ID.self, forKey: .selectedID)
        split = try container.decodeIfPresent(TabSplit.self, forKey: .split)
        normalizeSelection()
        if let split, tab(split.leading) == nil || tab(split.trailing) == nil || split.leading == split.trailing {
            self.split = nil
        }
    }

    public var isEmpty: Bool { tabs.isEmpty }
    public var selected: Tab? { selectedID.flatMap(tab(_:)) }

    public func tab(_ id: Tab.ID) -> Tab? { tabs.first { $0.id == id } }
    public func index(of id: Tab.ID) -> Int? { tabs.firstIndex { $0.id == id } }

    /// Inserts a tab right after `anchor` (like a link opened from a page), or at the end.
    @discardableResult
    public mutating func open(_ tab: Tab, after anchor: Tab.ID? = nil, selecting: Bool = true, at date: Date = Date()) -> Tab.ID {
        let position = anchor.flatMap(index(of:)).map { $0 + 1 } ?? tabs.endIndex
        tabs.insert(tab, at: position)
        if selecting || selectedID == nil { select(tab.id, at: date) }
        return tab.id
    }

    public mutating func select(_ id: Tab.ID, at date: Date = Date()) {
        guard let i = index(of: id) else { return }
        selectedID = id
        tabs[i].lastActiveAt = date
    }

    /// Selects the tab `offset` positions away, wrapping around (⌃Tab / ⌃⇧Tab).
    public mutating func selectAdjacent(offset: Int, at date: Date = Date()) {
        guard !tabs.isEmpty else { return }
        let current = selectedID.flatMap(index(of:)) ?? 0
        let count = tabs.count
        let next = ((current + offset) % count + count) % count
        select(tabs[next].id, at: date)
    }

    /// Selects by 0-based position. Like Safari and Chrome, ⌘9 means "last tab".
    public mutating func select(position: Int, at date: Date = Date()) {
        guard !tabs.isEmpty else { return }
        let i = position >= 8 ? tabs.count - 1 : position
        guard tabs.indices.contains(i) else { return }
        select(tabs[i].id, at: date)
    }

    /// Removes a tab. If it was selected, the most recently used remaining tab gets selected.
    @discardableResult
    public mutating func close(_ id: Tab.ID) -> Tab? {
        guard let i = index(of: id) else { return nil }
        let removed = tabs.remove(at: i)
        if split?.contains(id) == true { split = nil }
        if selectedID == id {
            selectedID = tabs.max { $0.lastActiveAt < $1.lastActiveAt }?.id
        }
        return removed
    }

    public mutating func move(_ id: Tab.ID, to destination: Int) {
        guard let from = index(of: id) else { return }
        let tab = tabs.remove(at: from)
        tabs.insert(tab, at: min(max(destination, 0), tabs.endIndex))
    }

    /// Moves a tab right before another one, or to the end. Lets the sidebar reorder the tabs it
    /// shows without knowing where hidden ones (a favorite's own tab) sit.
    public mutating func move(_ id: Tab.ID, before other: Tab.ID?) {
        guard id != other, let from = index(of: id) else { return }
        let tab = tabs.remove(at: from)
        let to = other.flatMap(index(of:)) ?? tabs.endIndex
        tabs.insert(tab, at: to)
    }

    public mutating func update(_ id: Tab.ID, _ change: (inout Tab) -> Void) {
        guard let i = index(of: id) else { return }
        change(&tabs[i])
    }

    // MARK: Split view

    /// The split on screen: the one holding the selected tab.
    public var visibleSplit: TabSplit? {
        guard let split, let selectedID, split.contains(selectedID) else { return nil }
        return split
    }

    /// The tabs on screen, left to right: one, or two in a split.
    public var visibleIDs: [Tab.ID] {
        if let visibleSplit { return [visibleSplit.leading, visibleSplit.trailing] }
        return selectedID.map { [$0] } ?? []
    }

    /// The tab to put beside the selected one when none is named: the one used most recently.
    public var splitCandidate: Tab.ID? {
        tabs.filter { $0.id != selectedID }.max { $0.lastActiveAt < $1.lastActiveAt }?.id
    }

    /// Shows the selected tab on the left and `other` on the right. Replaces any earlier split.
    /// Returns false when there is no second tab.
    @discardableResult
    public mutating func openSplit(with other: Tab.ID? = nil, fraction: Double = 0.5, at date: Date = Date()) -> Bool {
        guard let selectedID, let other = other ?? splitCandidate, other != selectedID, let i = index(of: other) else { return false }
        split = TabSplit(leading: selectedID, trailing: other, fraction: fraction)
        tabs[i].lastActiveAt = date
        return true
    }

    /// Ends the split; the selected tab fills the page again.
    public mutating func closeSplit() { split = nil }

    /// Swaps the two sides.
    public mutating func swapSplit() {
        guard let old = split else { return }
        split = TabSplit(leading: old.trailing, trailing: old.leading, fraction: 1 - old.fraction)
    }

    /// Moves the divider. `fraction` is the left side's share of the width.
    public mutating func resizeSplit(to fraction: Double) {
        split?.fraction = TabSplit.clamp(fraction)
    }

    private mutating func normalizeSelection() {
        if let id = selectedID, tab(id) != nil { return }
        selectedID = tabs.first?.id
    }
}

/// Two tabs side by side.
public struct TabSplit: Codable, Sendable, Equatable {
    public static let fractionRange: ClosedRange<Double> = 0.2...0.8

    public var leading: Tab.ID
    public var trailing: Tab.ID
    /// The left side's share of the width.
    public var fraction: Double

    public init(leading: Tab.ID, trailing: Tab.ID, fraction: Double = 0.5) {
        self.leading = leading
        self.trailing = trailing
        self.fraction = Self.clamp(fraction)
    }

    public func contains(_ id: Tab.ID) -> Bool { id == leading || id == trailing }

    /// The tab on the other side of `id`, if `id` is in the split.
    public func other(than id: Tab.ID) -> Tab.ID? {
        id == leading ? trailing : id == trailing ? leading : nil
    }

    static func clamp(_ fraction: Double) -> Double {
        fraction.isFinite ? min(max(fraction, fractionRange.lowerBound), fractionRange.upperBound) : 0.5
    }
}
