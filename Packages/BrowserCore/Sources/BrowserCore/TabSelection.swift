import Foundation

/// Several sidebar tabs picked at once, to close or move together. ⌘-click adds or removes one
/// tab, ⇧-click picks every tab from the last one clicked, like Finder. A plain click ends it.
///
/// The current tab counts as picked as soon as a selection starts, so ⌘-clicking one other tab
/// gives two. Ids of tabs that have since closed are skipped by `ids(in:)`.
public struct TabSelection: Equatable, Sendable {
    public private(set) var picked: Set<Tab.ID> = []
    /// Where a ⇧-click range starts: the tab clicked last.
    public private(set) var anchor: Tab.ID?

    public init() {}

    public var isEmpty: Bool { picked.isEmpty }

    public func contains(_ id: Tab.ID) -> Bool { picked.contains(id) }

    /// ⌘-click: adds the tab, or takes it out if it was picked. The first ⌘-click also picks
    /// `current`, the tab on screen.
    public mutating func toggle(_ id: Tab.ID, current: Tab.ID?) {
        if picked.isEmpty, let current, current != id { picked.insert(current) }
        if picked.remove(id) == nil { picked.insert(id) }
        anchor = id
        if picked.isEmpty { anchor = nil }
    }

    /// ⇧-click: picks every tab from the anchor (or `current`) to this one, in the sidebar's
    /// `order`, in place of what was picked. The anchor stays, so a second ⇧-click moves the end.
    public mutating func extend(to id: Tab.ID, current: Tab.ID?, in order: [Tab.ID]) {
        let start = anchor.flatMap { order.contains($0) ? $0 : nil } ?? current ?? id
        guard let from = order.firstIndex(of: start), let to = order.firstIndex(of: id) else {
            toggle(id, current: current)
            return
        }
        picked = Set(order[min(from, to)...max(from, to)])
        anchor = start
    }

    public mutating func clear() {
        picked = []
        anchor = nil
    }

    /// The picked tabs that are still in `order`, top to bottom.
    public func ids(in order: [Tab.ID]) -> [Tab.ID] { order.filter(picked.contains) }

    /// What a command on a row's tab acts on: every picked tab when the row is one of them,
    /// otherwise just that tab.
    public func targets(for id: Tab.ID, in order: [Tab.ID]) -> [Tab.ID] {
        let ids = ids(in: order)
        return ids.contains(id) ? ids : [id]
    }
}

extension Tab {
    /// The same page as a new tab of another profile: a new id, and no folder or opener, which
    /// belong to the profile it came from. The name and note the person gave it go along.
    public func movedToAnotherProfile(at date: Date = Date()) -> Tab {
        Tab(url: url, title: title, lastActiveAt: date, customTitle: customTitle, note: note)
    }
}
