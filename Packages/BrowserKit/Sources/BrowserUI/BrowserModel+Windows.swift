import AppKit
import BrowserCore

/// Browser windows (AR-08). Each window has a `WindowState`; the model keeps the one in front,
/// which shows the active profile and which commands act on. Two windows can show one profile:
/// each has its own number there (`slot`), and the profile keeps a selected tab and split for
/// each (`WindowSelection`); the front window's is the one `tabs` reads. docs/features/windows.md.
extension BrowserModel {
    /// Adds a window, with the number it asked for on its profile if no other window there has it.
    /// The first one comes in front.
    func addWindow(_ window: WindowState) {
        guard !windows.contains(where: { $0 === window }) else { return }
        let taken = slots(on: window.profileID, except: window)
        if taken.contains(window.slot) { window.slot = WindowProfiles.freeSlot(taken: taken) }
        windows.append(window)
        if frontWindow == nil {
            frontWindow = window
            showFrontWindowSelection()
        }
    }

    /// A window closed. The next one that becomes key comes in front.
    func removeWindow(_ window: WindowState) {
        windows.removeAll { $0 === window }
        leave(window.profileID, slot: window.slot, by: window)
        if frontWindow === window { frontWindow = nil }
    }

    /// The numbers the windows other than `window` have on `profile`.
    func slots(on profile: Profile.ID, except window: WindowState) -> [Int] {
        windows.filter { $0 !== window && $0.profileID == profile }.map(\.slot)
    }

    /// `window` stopped showing `profile`: its selection there goes, or stays as the profile's own
    /// when no other window shows it.
    private func leave(_ profile: Profile.ID, slot: Int, by window: WindowState) {
        let remaining = slots(on: profile, except: window)
        profileStore.sessions[profile]?.editTabs { $0.windowLeft(slot, remaining: remaining) }
    }

    /// The active profile's tabs answer with the front window's selection, which commands, the
    /// keyboard and agents' Follow change.
    func showFrontWindowSelection() {
        guard let front = frontWindow, !front.isPrivate, front.profileID == profiles.activeID else { return }
        let shown = session(for: front.profileID)
        if shown.tabs.activeWindow != front.slot { shown.editTabs { $0.activate(window: front.slot) } }
    }

    /// The active profile changed while the same window stayed in front (⌃1…⌃9, a site rule, a
    /// deleted profile): that window leaves its profile and takes the next free number on the new one.
    func activeProfileChanged() {
        guard let front = frontWindow, front.profileID != profiles.activeID else { return }
        let previous = front.profileID
        front.profileID = profiles.activeID
        leave(previous, slot: front.slot, by: front)
        front.slot = WindowProfiles.freeSlot(taken: slots(on: front.profileID, except: front))
        showFrontWindowSelection()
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
        showFrontWindowSelection()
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

    /// After a profile is deleted: a window behind that showed it closes. The front window shows
    /// the profile that became active, beside any other window on it.
    func windowsAfterDeleting(_ id: Profile.ID) {
        for window in windows where window !== frontWindow && window.profileID == id && !window.isPrivate {
            windowActions?.close(window)
        }
    }

    /// `window.new`: the profile the new window shows. Asking for one that has a window brings it
    /// in front. With every profile in a window, another window on the profile in front.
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
        } else if frontWindow?.isPrivate != true {
            profile = activeProfile
        } else {
            throw CommandError.unavailable("Every profile already has a window. Add a profile to open another.")
        }
        actions.open(profile.id)
        return CommandResult(String(localized: "New window for \(profile.name)."))
    }

    /// `tabs.moveToWindow`: the tab opens again in the profile the other window shows, selected
    /// there, and that window comes to the front.
    func moveTabToWindow(_ invocation: CommandInvocation) throws -> CommandResult {
        let id = try invocation.string("id").map { try tabID($0) } ?? requireSelected()
        guard let front = frontWindow, let index = windows.firstIndex(where: { $0 === front }) else {
            throw CommandError.unavailable("No window is open.")
        }
        guard let targetIndex = WindowProfiles.target(requested: invocation.integer("window"), front: index, count: windows.count) else {
            if windows.count < 2 { throw CommandError.unavailable("Open another window first (⌘N).") }
            throw CommandError.invalidValue("window", "\(invocation.integer("window") ?? 0)")
        }
        let target = windows[targetIndex]
        guard !target.isPrivate else { throw CommandError.unavailable("Tabs can't move into the private window.") }
        if target.profileID == profiles.activeID, !isPrivate { return showTab(id, in: target) }
        // The tab is selected in that window's own selection, even when another window shows the profile too.
        session(for: target.profileID).editTabs { $0.activate(window: target.slot) }
        let result = try move([id], toProfile: target.profileID.uuidString, selecting: true)
        focus(target)
        return result
    }

    /// Another window on the same profile has the tab already: it shows it, and this window shows
    /// the tab used before.
    private func showTab(_ id: Tab.ID, in target: WindowState) -> CommandResult {
        session.editTabs { list in
            guard list.visibleIDs.contains(id), let other = list.recentlyUsedIDs.first(where: { $0 != id }) else { return }
            list.select(other)
        }
        focus(target)
        select(id)
        return CommandResult(String(localized: "Moved the tab to the other window."))
    }

    /// The window under the pointer while a tab is dragged out of this one, if it is another
    /// browser window that can take it.
    func windowUnderPointer() -> WindowState? {
        guard !isPrivate, let window = windowActions?.window(atScreenPoint: NSEvent.mouseLocation),
              window !== frontWindow, !window.isPrivate else { return nil }
        return window
    }

    /// A window's number for `tabs.moveToWindow`: 1 for the oldest.
    func number(of window: WindowState) -> Int? { windows.firstIndex { $0 === window }.map { $0 + 1 } }

    /// The session on screen in `window`: the front window's is `session`.
    func session(shownIn window: WindowState?) -> ProfileSession {
        guard let window, window !== frontWindow else { return session }
        if window.isPrivate, let privateSession { return privateSession }
        return session(for: window.profileID)
    }

    /// What `window`'s views show. Nil: the front window. A window behind shows its own selection,
    /// and not the pages the front window shows of the same profile.
    func content(of window: WindowState?) -> WindowContent {
        let shown = session(shownIn: window)
        guard let window, window !== frontWindow, !window.isPrivate else { return WindowContent(session: shown) }
        return WindowContent(session: shown, window: window.slot, elsewhere: shown === session ? Set(session.tabs.visibleIDs) : [])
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
        CommandRunner([.tabsMoveToWindow]) { model, invocation, _ in try model.moveTabToWindow(invocation) },
    ]
}

/// What only the app can do with windows: open one on a profile, bring one in front, close one.
@MainActor
protocol WindowActions: AnyObject {
    func open(_ profile: Profile.ID)
    func focus(_ window: WindowState)
    func close(_ window: WindowState)
    /// The browser window on top at a point on screen.
    func window(atScreenPoint point: NSPoint) -> WindowState?
}
