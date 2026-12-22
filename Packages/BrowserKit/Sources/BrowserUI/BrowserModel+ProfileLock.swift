import AppKit
import BrowserCore
import LocalAuthentication
import SwiftUI

/// Lock a profile or private windows with Touch ID (`ProfileLock`): the window stays covered
/// until Touch ID or the Mac's password unlocks it. Profiles picked in Settings › Privacy lock by
/// themselves at launch and when you come back after a while away; `profiles.lock` locks now.
extension BrowserModel {
    /// What the window shows now: the active profile, or the private window.
    var lockTarget: ProfileLock.Target { ProfileLock.target(activeProfile: profiles.activeID, isPrivate: isPrivate) }

    /// The window is covered.
    public var isLocked: Bool { lockedTargets.contains(lockTarget) }

    /// At launch: what locks by itself starts locked, and time away is watched from now on.
    public func startProfileLocks() {
        lockNowWhatLocksByItself()
        let app = NotificationCenter.default, workspace = NSWorkspace.shared.notificationCenter
        let screen = DistributedNotificationCenter.default()
        let away: @Sendable (Notification) -> Void = { _ in Task { @MainActor [weak self] in self?.wentAway() } }
        let back: @Sendable (Notification) -> Void = { _ in Task { @MainActor [weak self] in self?.cameBack() } }
        lockObservers = [
            app.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main, using: away),
            workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main, using: away),
            workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main, using: away),
            app.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: back),
            workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main, using: back),
            workspace.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main, using: back),
            // Locking the Mac (⌃⌘Q, a hot corner) while Koru is in front, with the screen still on.
            screen.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main, using: away),
            screen.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main, using: back),
        ]
    }

    private func wentAway() {
        if awaySince == nil { awaySince = Date() }
    }

    private func cameBack() {
        // Only when Koru is in front again: waking the screen behind another app keeps counting.
        guard NSApp.isActive else { return }
        if ProfileLock.awayLongEnough(since: awaySince, now: Date(), settings: settings) { lockNowWhatLocksByItself() }
        awaySince = nil
    }

    /// The private window only while one is open: a new one starts unlocked.
    private func lockNowWhatLocksByItself() {
        var targets = ProfileLock.lockableTargets(settings: settings)
        if !isPrivate { targets.remove(.privateWindow) }
        lockedTargets.formUnion(targets)
    }

    static let profileLockCommands = [
        CommandRunner([.profilesLock, .profilesUnlock, .profilesSetLock, .settingsLockPrivateWindows, .settingsLockAfter]) { model, invocation, _ in
            try await model.runProfileLockCommand(invocation)
        },
    ]

    func runProfileLockCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .profilesLock:
            lockedTargets.insert(lockTarget)
            return CommandResult(isPrivate ? "The private window is locked." : "\(activeProfile.name) is locked.")
        case .profilesUnlock:
            guard isLocked else { return CommandResult("Nothing is locked.") }
            let target = lockTarget
            let name = isPrivate ? String(localized: "the private window") : activeProfile.name
            guard try await Self.authenticate(reason: String(localized: "unlock \(name)")) else {
                throw CommandError.unavailable("Not unlocked.")
            }
            lockedTargets.remove(target)
            return CommandResult("\(name) is unlocked.")
        case .profilesSetLock:
            let profile = try invocation.string("profile").map(findProfile) ?? activeProfile
            let locks = invocation.boolean("enabled") ?? !settings.lockedProfiles.contains(profile.id)
            ProfileLock.setLocks(profile.id, locks, in: &settings)
            return CommandResult(locks
                ? "\(profile.name) locks with Touch ID after \(settings.lockAfterMinutes) minutes away, and at launch."
                : "\(profile.name) no longer locks by itself.")
        case .settingsLockPrivateWindows:
            settings.locksPrivateWindows = invocation.boolean("enabled") ?? !settings.locksPrivateWindows
            return CommandResult(settings.locksPrivateWindows
                ? "Private windows lock with Touch ID after \(settings.lockAfterMinutes) minutes away."
                : "Private windows no longer lock by themselves.")
        default:
            let minutes = invocation.integer("minutes") ?? -1
            guard ProfileLock.afterChoices.contains(minutes) else { throw CommandError.invalidValue("number of minutes", String(minutes)) }
            settings.lockAfterMinutes = minutes
            return CommandResult("Locked profiles cover themselves after \(minutes) minutes away.")
        }
    }

    /// Touch ID, or the Mac's password where there is no Touch ID. False when cancelled.
    private static func authenticate(reason: String) async throws -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw CommandError.unavailable("This Mac can't check who you are: \(error?.localizedDescription ?? "no Touch ID or password").")
        }
        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}

/// Over the whole window while it's locked: nothing behind it shows, and it takes the keyboard.
struct LockCover: View {
    let model: BrowserModel
    let window: WindowState
    @State private var asked = false
    /// Why the last try didn't unlock. Shown here: toasts sit under the cover.
    @State private var problem: String?

    private var shown: WindowContent { model.content(of: window) }
    private var profileName: String { (model.profiles.profile(shown.profileID) ?? model.activeProfile).name }

    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(shown.isPrivate ? String(localized: "Private Window Locked") : String(localized: "\(profileName) Is Locked"))
                    .font(.title2.weight(.semibold))
                if let problem {
                    Text(problem).font(.callout).foregroundStyle(.secondary)
                }
                Button(action: unlock) {
                    Label("Unlock with Touch ID", systemImage: "touchid")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Locked"))
        .onAppear(perform: askOnce)
        .onChange(of: model.isLocked(in: window)) { _, locked in
            if locked { askOnce() } else { asked = false }
        }
        // A locked window that comes in front asks then.
        .onChange(of: model.isFront(window)) { _, front in
            if front { askOnce() }
        }
    }

    /// Asks for Touch ID as soon as the cover shows, once; the button asks again.
    private func askOnce() {
        // Only the window in front asks: unlocking acts on what it shows.
        guard model.isLocked(in: window), window === model.frontWindow, !asked, NSApp.isActive else { return }
        asked = true
        unlock()
    }

    private func unlock() {
        Task {
            do {
                try await model.run(CommandInvocation(.profilesUnlock))
                problem = nil
            } catch {
                problem = (error as? CommandError)?.description ?? error.localizedDescription
            }
        }
    }
}
