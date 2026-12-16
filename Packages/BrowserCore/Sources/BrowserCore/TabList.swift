import Foundation

/// The ordered tabs of a window and which one is selected.
/// Value type with pure mutations, so every rule here is unit tested.
public struct TabList: Codable, Sendable, Equatable {
    public private(set) var tabs: [Tab]
    public private(set) var selectedID: Tab.ID?

    public init(tabs: [Tab] = [], selectedID: Tab.ID? = nil) {
        self.tabs = tabs
        self.selectedID = selectedID
        normalizeSelection()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tabs = try container.decodeIfPresent([Tab].self, forKey: .tabs) ?? []
        selectedID = try container.decodeIfPresent(Tab.ID.self, forKey: .selectedID)
        normalizeSelection()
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

    public mutating func update(_ id: Tab.ID, _ change: (inout Tab) -> Void) {
        guard let i = index(of: id) else { return }
        change(&tabs[i])
    }

    private mutating func normalizeSelection() {
        if let id = selectedID, tab(id) != nil { return }
        selectedID = tabs.first?.id
    }
}
