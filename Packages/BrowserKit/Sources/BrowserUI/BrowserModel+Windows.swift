import BrowserCore
import Foundation

/// Browser windows (AR-08). Each window has a `WindowState`; the model keeps the one in front,
/// which shows the active profile and which commands act on. A profile shows in one window at a
/// time, so each profile's selected tab and split belong to one window. docs/features/windows.md.
extension BrowserModel {
    /// Adds a window. The first one comes in front.
    func addWindow(_ window: WindowState) {
        guard !windows.contains(where: { $0 === window }) else { return }
        windows.append(window)
        if frontWindow == nil { frontWindow = window }
    }

    /// A window closed. The next one that becomes key comes in front.
    func removeWindow(_ window: WindowState) {
        windows.removeAll { $0 === window }
        if frontWindow === window { frontWindow = nil }
    }

    /// `window` became key: it shows the active profile from now on, and the window it replaces
    /// keeps showing the profile it had. The command bar stays with the window it opened in.
    func bringToFront(_ window: WindowState) {
        guard window !== frontWindow else { return }
        if commandBar != nil { dismissCommandBar() }
        frontWindow?.profileID = profiles.activeID
        frontWindow = window
        if window.profileID != profiles.activeID, profiles.profile(window.profileID) != nil {
            profileStore.profiles.activate(window.profileID)
        }
    }

    /// The window behind the front one that shows `profile`, if any.
    func window(showing profile: Profile.ID) -> WindowState? {
        windows.first { $0 !== frontWindow && !$0.isPrivate && $0.profileID == profile }
    }

    /// The profiles on screen in some window: the active one and those of the windows behind.
    var shownProfileIDs: Set<Profile.ID> {
        Set(windows.filter { $0 !== frontWindow && !$0.isPrivate }.map(\.profileID)).union([profiles.activeID])
    }

    /// Puts `window` in front, as a click on it would.
    func focus(_ window: WindowState) {
        windowActions?.focus(window)
        bringToFront(window)
    }

    /// After a profile is deleted: a window behind that showed it closes, and the front window
    /// never shows a profile another window shows.
    func windowsAfterDeleting(_ id: Profile.ID) {
        for window in windows where window !== frontWindow && window.profileID == id && !window.isPrivate {
            windowActions?.close(window)
        }
        guard let other = window(showing: profiles.activeID) else { return }
        let shown = windows.filter { $0 !== frontWindow }.map(\.profileID)
        if let free = WindowProfiles.forNewWindow(order: profiles.profiles.map(\.id), shown: shown) {
            profileStore.profiles.activate(free)
        } else {
            windowActions?.close(other)
        }
    }

    /// `window.new`: the profile the new window shows. Asking for one that has a window brings it in front.
    func runWindowCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        guard let actions = windowActions else { throw CommandError.unavailable("Koru can't open windows here.") }
        let shown = Array(shownProfileIDs)
        let profile: Profile
        if let key = invocation.string("profile"), !key.isEmpty {
            profile = try findProfile(key)
            if profile.id == profiles.activeID, frontWindow?.isPrivate != true {
                return CommandResult(String(localized: "This window shows \(profile.name)."))
            }
            if let open = window(showing: profile.id) {
                focus(open)
                return CommandResult(String(localized: "\(profile.name) already has a window."))
            }
        } else if let free = WindowProfiles.forNewWindow(order: profiles.profiles.map(\.id), shown: shown).flatMap({ profiles.profile($0) }) {
            profile = free
        } else {
            throw CommandError.unavailable("Every profile already has a window. Add a profile to open another.")
        }
        actions.open(profile.id)
        return CommandResult(String(localized: "New window for \(profile.name)."))
    }

    /// The session on screen in `window`: the front window's is `session`.
    func session(shownIn window: WindowState?) -> ProfileSession {
        guard let window, window !== frontWindow else { return session }
        if window.isPrivate, let privateSession { return privateSession }
        return session(for: window.profileID)
    }

    /// What `window`'s views show. Nil: the front window.
    func content(of window: WindowState?) -> WindowContent {
        WindowContent(session: session(shownIn: window))
    }

    /// Whether what `window` shows is locked (`ProfileLock`). Nil: the front window.
    func isLocked(in window: WindowState?) -> Bool {
        let shown = content(of: window)
        return lockedTargets.contains(ProfileLock.target(activeProfile: shown.profileID, isPrivate: shown.isPrivate))
    }

    /// Whether `window` is the one commands act on. Nil: the front window.
    func isFront(_ window: WindowState?) -> Bool { window == nil || window === frontWindow }

    static let windowCommands = [
        CommandRunner([.windowNew]) { model, invocation, _ in try model.runWindowCommand(invocation) },
    ]
}

/// What only the app can do with windows: open one on a profile, bring one in front, close one.
@MainActor
protocol WindowActions: AnyObject {
    func open(_ profile: Profile.ID)
    func focus(_ window: WindowState)
    func close(_ window: WindowState)
}
