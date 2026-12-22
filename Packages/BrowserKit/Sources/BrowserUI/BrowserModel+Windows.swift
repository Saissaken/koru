import BrowserCore
import Foundation

/// Browser windows (AR-08). Each window has a `WindowState`; the model keeps the one in front,
/// which shows the active profile and which commands act on.
extension BrowserModel {
    /// Adds a window. The first one comes in front.
    func addWindow(_ window: WindowState) {
        guard !windows.contains(where: { $0 === window }) else { return }
        windows.append(window)
        if frontWindow == nil { frontWindow = window }
    }

    /// `window` became key: it shows the active profile from now on, and the window it replaces
    /// keeps showing the profile it had.
    func bringToFront(_ window: WindowState) {
        guard window !== frontWindow else { return }
        frontWindow?.profileID = profiles.activeID
        frontWindow = window
        if !window.isPrivate, window.profileID != profiles.activeID, profiles.profile(window.profileID) != nil {
            profileStore.profiles.activate(window.profileID)
        }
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
}

extension BrowserModel {
    /// Whether what `window` shows is locked (`ProfileLock`). Nil: the front window.
    func isLocked(in window: WindowState?) -> Bool {
        let shown = content(of: window)
        return lockedTargets.contains(ProfileLock.target(activeProfile: shown.profileID, isPrivate: shown.isPrivate))
    }
}

extension BrowserModel {
    /// Whether `window` is the one commands act on. Nil: the front window.
    func isFront(_ window: WindowState?) -> Bool { window == nil || window === frontWindow }
}
