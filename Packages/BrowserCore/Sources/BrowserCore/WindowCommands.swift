import Foundation

// More than one window (AR-08). A window shows one profile, and a profile shows in one window at
// a time: each profile keeps one selected tab and one split, so two windows never fight over a
// page. See docs/features/windows.md.
extension CommandID {
    public static let windowNew: CommandID = "window.new"
}

extension CommandCatalog {
    static let windowCommands: [CommandDescriptor] = [
        .init(.windowNew, title: "New Window",
              summary: "Opens another window on a profile that has none: the one named, or the next in the sidebar's order. A profile shows in one window at a time; asking for one that has a window brings that window to the front.",
              keywords: ["window", "new window", "another window", "second window", "open window"],
              arguments: [.init("profile", required: false, summary: "A profile's name or id. Default: the first profile without a window.")],
              symbol: "macwindow.badge.plus", availableToAgents: false),
    ]
}

/// Which profile a window shows.
public enum WindowProfiles {
    /// The profile a new window shows: the first in the sidebar's `order` that no window `shown`
    /// already. Nil when every profile has a window.
    public static func forNewWindow(order: [Profile.ID], shown: [Profile.ID]) -> Profile.ID? {
        order.first { !shown.contains($0) }
    }
}

/// The open windows, in Windows.json, so they come back after a relaunch. Session.json doesn't
/// change: tabs stay per profile, and each window names the profile it shows.
public struct SavedWindows: Codable, Equatable, Sendable, VersionedFile {
    public struct Window: Codable, Equatable, Sendable {
        public var profileID: Profile.ID
        /// The window's frame as AppKit writes it (`NSStringFromRect`); nil for the default place.
        public var frame: String?

        public init(profileID: Profile.ID, frame: String? = nil) {
            self.profileID = profileID
            self.frame = frame
        }
    }

    /// The window in front first.
    public var windows: [Window]

    public init(windows: [Window] = []) {
        self.windows = windows
    }

    /// The windows to open again behind the first one, which shows `active`: each saved profile
    /// that still exists, once, in the saved order.
    public func toRestore(existing: [Profile.ID], active: Profile.ID) -> [Window] {
        var seen: Set<Profile.ID> = [active]
        return windows.filter { window in
            guard existing.contains(window.profileID), !seen.contains(window.profileID) else { return false }
            seen.insert(window.profileID)
            return true
        }
    }
}
