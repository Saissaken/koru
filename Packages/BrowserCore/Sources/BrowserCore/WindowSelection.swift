import Foundation

/// One window's view of a profile's tabs (AR-08): the tab it shows, its split and the tabs it
/// used last. Two windows can show one profile, each with its own selection; `TabList` keeps the
/// front window's as its own `selectedID` and `split`, and the others beside it. Saved in
/// Session.json under `windows` (version 2); window 0 is the profile's first window, the one
/// whose selection version 1 kept. See docs/features/windows.md.
public struct WindowSelection: Codable, Sendable, Equatable {
    /// The window's number on this profile: 0 for the first window that shows it, then 1, 2…
    public internal(set) var window: Int
    public internal(set) var selectedID: Tab.ID?
    public internal(set) var split: TabSplit?
    /// Tabs from the most recently selected, for ⌃Tab.
    var recentIDs: [Tab.ID] = []

    init(window: Int, selectedID: Tab.ID? = nil) {
        self.window = window
        self.selectedID = selectedID
    }

    private enum CodingKeys: String, CodingKey { case window, selectedID, split, recentIDs }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        window = try container.decodeIfPresent(Int.self, forKey: .window) ?? 0
        selectedID = try container.decodeIfPresent(Tab.ID.self, forKey: .selectedID)
        // A split that no longer makes sense is dropped, not the whole selection.
        split = try? container.decodeIfPresent(TabSplit.self, forKey: .split)
        recentIDs = try container.decodeIfPresent([Tab.ID].self, forKey: .recentIDs) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(window, forKey: .window)
        try container.encodeIfPresent(selectedID, forKey: .selectedID)
        try container.encodeIfPresent(split, forKey: .split)
        try container.encode(recentIDs, forKey: .recentIDs)
    }

    /// The tabs on screen in this window: the selected one, or its split.
    var visibleIDs: [Tab.ID] {
        if let split, let selectedID, split.contains(selectedID) { return split.ids }
        return selectedID.map { [$0] } ?? []
    }
}

extension TabList: VersionedFile {
    /// Version 2 keeps a selection a window (`windows`); version 1 kept one, at the top level,
    /// and it becomes window 0's.
    public static let fileSchema = SavedFileSchema(version: 2, migrations: [
        1: { object in
            var first: [String: Any] = ["window": 0]
            for key in ["selectedID", "split", "recentIDs"] { first[key] = object.removeValue(forKey: key) }
            object["windows"] = [first]
        },
    ])
}

extension TabList {
    /// The window whose selection `selectedID`, `split` and the recent tabs are: the one in front.
    public var activeWindow: Int { current.window }

    /// The windows with a selection of their own here, lowest first.
    public var windowNumbers: [Int] { ([current] + otherWindows).map(\.window).sorted() }

    /// The tabs on screen in any window of the profile, which sleep and the Archive leave alone.
    public var visibleInEveryWindow: Set<Tab.ID> {
        Set(([current] + otherWindows).flatMap(\.visibleIDs))
    }

    /// Makes `window`'s selection the one `select`, splits and ⌃Tab change: that window came in
    /// front. A window new to the profile starts on the tab used most recently that no other
    /// window shows, or on none.
    public mutating func activate(window: Int) {
        guard window != current.window else { return }
        let next: WindowSelection
        if let index = otherWindows.firstIndex(where: { $0.window == window }) {
            next = otherWindows.remove(at: index)
        } else {
            let shown = visibleInEveryWindow
            next = WindowSelection(window: window, selectedID: recentlyUsedIDs.first { !shown.contains($0) })
        }
        otherWindows.append(current)
        current = next
        returnTarget = nil
    }

    /// The list as `window` shows it, for a window behind the one in front.
    public func seen(fromWindow window: Int) -> TabList {
        guard window != current.window else { return self }
        var list = self
        list.activate(window: window)
        return list
    }

    /// `window` stopped showing the profile: it closed or moved to another one. `remaining` are
    /// the windows that still show it. Their selections stay and every other goes, except when
    /// none is left: then the one leaving stays, as window 0's, for the next window to show.
    public mutating func windowLeft(_ window: Int, remaining: [Int]) {
        var kept = [current] + otherWindows
        if remaining.isEmpty {
            var last = kept.first { $0.window == window } ?? current
            last.window = 0
            kept = [last]
        } else {
            kept.removeAll { $0.window == window || !remaining.contains($0.window) }
        }
        let active = kept.first { $0.window == current.window } ?? kept.first ?? WindowSelection(window: remaining.min() ?? 0)
        if active.window != current.window || active.selectedID != current.selectedID { returnTarget = nil }
        current = active
        otherWindows = kept.filter { $0.window != active.window }
    }

    /// Changes every window's selection the same way.
    mutating func updateEveryWindow(_ change: (inout WindowSelection) -> Void) {
        change(&current)
        for index in otherWindows.indices { change(&otherWindows[index]) }
    }
}
