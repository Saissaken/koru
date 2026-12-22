import Foundation

// More than one window (AR-08). A window shows one profile. ⌘N opens one on a profile without a
// window, and once every profile has one, another on the profile in front, with its own selected
// tab and split (`WindowSelection.swift`). See docs/features/windows.md.
extension CommandID {
    public static let windowNew: CommandID = "window.new"
    public static let tabsMoveToWindow: CommandID = "tabs.moveToWindow"
}

extension CommandCatalog {
    static let windowCommands: [CommandDescriptor] = [
        .init(.windowNew, title: "New Window",
              summary: "Opens another window on a profile that has none: the one named, or the next in the sidebar's order. Once every profile has a window, opens another on the profile in front, with its own selected tab. Asking for a profile that has a window brings that window to the front.",
              keywords: ["window", "new window", "another window", "second window", "open window"],
              arguments: [.init("profile", required: false, summary: "A profile's name or id. Default: the first profile without a window.")],
              symbol: "macwindow.badge.plus", availableToAgents: false),
        .init(.tabsMoveToWindow, title: "Move Tab to Other Window",
              summary: "Moves the tab to another window, which comes to the front with it. A window shows one profile, so the page opens again there with that profile's sign-ins, as Move to Profile does.",
              keywords: ["window", "move", "tab", "other window", "send"],
              arguments: [.init("id", required: false, summary: "The tab. Default: the current tab."),
                          .init("window", .integer, required: false, summary: "The window's number, oldest first: 1, 2 and so on. Default: the next window.")],
              symbol: "macwindow.on.rectangle", availableToAgents: false),
    ]
}

/// Which profile a window shows.
public enum WindowProfiles {
    /// The window a tab moves to: `requested` (1 = the oldest window), or else the one after
    /// `front` in the list, wrapping around. Nil when there is no other window or the number is wrong.
    public static func target(requested: Int?, front: Int, count: Int) -> Int? {
        guard count > 1, (0..<count).contains(front) else { return nil }
        guard let requested else { return (front + 1) % count }
        let index = requested - 1
        return (0..<count).contains(index) && index != front ? index : nil
    }

    /// The profile a new window shows: the first in the sidebar's `order` that no window `shown`
    /// already. Nil when every profile has a window.
    public static func forNewWindow(order: [Profile.ID], shown: [Profile.ID]) -> Profile.ID? {
        order.first { !shown.contains($0) }
    }

    /// A window's number on a profile (`TabList.activate(window:)`): the lowest that the other
    /// windows on it haven't `taken`.
    public static func freeSlot(taken: [Int]) -> Int {
        var slot = 0
        while taken.contains(slot) { slot += 1 }
        return slot
    }
}

/// The open windows, in Windows.json, so they come back after a relaunch. Each names the profile
/// it shows and its number there, whose selected tab the profile's Session.json keeps.
public struct SavedWindows: Codable, Equatable, Sendable, VersionedFile {
    public struct Window: Codable, Equatable, Sendable {
        public var profileID: Profile.ID
        /// The window's frame as AppKit writes it (`NSStringFromRect`); nil for the default place.
        public var frame: String?
        /// The window's number on its profile (`WindowSelection.window`); nil, from before, is 0.
        public var slot: Int?

        public init(profileID: Profile.ID, frame: String? = nil, slot: Int? = nil) {
            self.profileID = profileID
            self.frame = frame
            self.slot = slot
        }
    }

    /// The window in front first.
    public var windows: [Window]

    public init(windows: [Window] = []) {
        self.windows = windows
    }

    /// The number the main window had on `active`, the profile it opens on at launch.
    public func mainSlot(on active: Profile.ID) -> Int {
        windows.first { $0.profileID == active }?.slot ?? 0
    }

    /// The windows to open again behind the main one, which shows `active` (the first saved window
    /// on it): each saved window on a profile that still exists, once, in the saved order.
    public func toRestore(existing: [Profile.ID], active: Profile.ID) -> [Window] {
        var seen: Set<String> = ["\(active.uuidString) \(mainSlot(on: active))"]
        return windows.filter { window in
            existing.contains(window.profileID) && seen.insert("\(window.profileID.uuidString) \(window.slot ?? 0)").inserted
        }
    }
}
