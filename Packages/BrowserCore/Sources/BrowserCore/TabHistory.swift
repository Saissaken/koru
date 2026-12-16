import Foundation

/// Each tab's back and forward history, as WebKit saves it (opaque bytes), so Back still works
/// after Koru restarts, after a tab sleeps and after a closed tab is reopened.
/// Kept apart from `TabList` so the sidebar doesn't redraw every time a page changes.
public struct TabHistories: Codable, Hashable, Sendable {
    /// One tab's history above this size is dropped; the tab still reopens at its address.
    public static let maxBytesPerTab = 512 * 1024

    public private(set) var states: [Tab.ID: Data]

    public init(states: [Tab.ID: Data] = [:]) {
        self.states = states.filter { $0.value.count <= Self.maxBytesPerTab && !$0.value.isEmpty }
    }

    public subscript(id: Tab.ID) -> Data? {
        get { states[id] }
        set {
            if let newValue, !newValue.isEmpty, newValue.count <= Self.maxBytesPerTab {
                states[id] = newValue
            } else {
                states[id] = nil
            }
        }
    }

    /// Forgets tabs that are neither open nor reopenable.
    public mutating func keep(only ids: Set<Tab.ID>) {
        states = states.filter { ids.contains($0.key) }
    }

    public var isEmpty: Bool { states.isEmpty }
}
