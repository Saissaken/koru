import Foundation

/// Lock a profile, or private windows, with Touch ID: after a while away the window stays covered
/// until you unlock it. Off until you pick a profile in Settings › Privacy or run `profiles.lock`.
/// The Mac side asks Touch ID (or the Mac's password) and covers the window; the rules are here.
public enum ProfileLock {
    /// What locks: one profile, or the private window.
    public enum Target: Hashable, Sendable {
        case profile(Profile.ID)
        case privateWindow
    }

    /// Minutes away before a lock, as Settings offers them.
    public static let afterChoices = [1, 5, 15, 60]

    /// A stored value Settings can show; anything else falls back to 5 minutes.
    public static func validAfter(_ minutes: Int) -> Int { afterChoices.contains(minutes) ? minutes : 5 }

    /// The target the window shows now.
    public static func target(activeProfile: Profile.ID, isPrivate: Bool) -> Target {
        isPrivate ? .privateWindow : .profile(activeProfile)
    }

    /// Whether a target locks by itself, after time away and at launch.
    public static func locksByItself(_ target: Target, settings: BrowserSettings) -> Bool {
        switch target {
        case .profile(let id): settings.lockedProfiles.contains(id)
        case .privateWindow: settings.locksPrivateWindows
        }
    }

    /// Every target that locks by itself.
    public static func lockableTargets(settings: BrowserSettings) -> Set<Target> {
        var targets = Set(settings.lockedProfiles.map(Target.profile))
        if settings.locksPrivateWindows { targets.insert(.privateWindow) }
        return targets
    }

    /// Whether being away from `since` to `now` is long enough to lock.
    public static func awayLongEnough(since: Date?, now: Date, settings: BrowserSettings) -> Bool {
        guard let since else { return false }
        return now.timeIntervalSince(since) >= Double(validAfter(settings.lockAfterMinutes)) * 60
    }

    /// While the window is locked, only these run: unlocking, locking, leaving for another
    /// profile, and closing the private window. Everything else could show what's behind the cover.
    public static let allowedWhileLocked: Set<CommandID> = [
        .profilesUnlock, .profilesLock, .profilesSwitch, .profilesSwitchPosition, .profilesNext, .profilesPrevious, .privateClose,
    ]

    /// Turns a profile's lock on or off in the settings. Returns whether it changed.
    @discardableResult
    public static func setLocks(_ profileID: Profile.ID, _ locks: Bool, in settings: inout BrowserSettings) -> Bool {
        let has = settings.lockedProfiles.contains(profileID)
        guard has != locks else { return false }
        if locks { settings.lockedProfiles.append(profileID) } else { settings.lockedProfiles.removeAll { $0 == profileID } }
        return true
    }
}
