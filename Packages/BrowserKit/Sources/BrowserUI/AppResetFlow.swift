import AppKit
import BrowserCore
import Darwin
import WebEngine

/// `app.reset`: asks, quits, and the Koru that opens next deletes everything before it loads
/// anything. `AppReset` says why it takes a relaunch and what goes.
@MainActor
enum AppResetFlow {
    static var reset: AppReset {
        AppReset(library: FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0],
                 bundleID: Bundle.main.bundleIdentifier ?? "Koru",
                 ownsLibrary: ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil)
    }

    /// What went wrong with the reset this launch did, for `reportProblem`.
    private static var problem: String?

    // MARK: Asking

    static func confirmAndRestart(model: BrowserModel) async throws -> CommandResult {
        guard await confirm(in: NSApp.keyWindow) else { return CommandResult(String(localized: "Nothing was deleted.")) }
        let reset = Self.reset
        try reset.request(.init(processID: ProcessInfo.processInfo.processIdentifier, updateChannel: model.settings.updateChannel))
        // A downloaded update installs as this Koru quits: let it reopen Koru, and that one resets.
        if let restart = model.restartToUpdate {
            restart()
            return CommandResult()
        }
        // The new Koru waits for this one, so this one never waits long for it.
        let quitAnyway = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { exit(0) }
        }
        do {
            try await openAnotherKoru()
        } catch {
            quitAnyway.cancel()
            reset.cancel()
            throw CommandError.unavailable(String(localized: "Koru couldn't restart, so nothing was deleted: \(error.localizedDescription)"))
        }
        // Quits without saving: what it would save is about to go.
        exit(0)
    }

    private static func confirm(in window: NSWindow?) async -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = String(localized: "Reset Koru?")
        alert.informativeText = String(localized: """
            Koru deletes everything it keeps on this Mac and opens again like a new install: every profile with its tabs, \
            history, favorites, sign-ins and website data, extensions, connected agents and settings.

            Downloaded files stay, and so does your update channel. This can't be undone.
            """)
        let erase = alert.addButton(withTitle: String(localized: "Delete Everything and Restart"))
        erase.hasDestructiveAction = true
        // Return must not erase everything by reflex; it takes a click.
        erase.keyEquivalent = ""
        alert.addButton(withTitle: String(localized: "Cancel"))
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window { await alert.beginSheetModal(for: window) } else { alert.runModal() }
        return response == .alertFirstButtonReturn
    }

    /// Opens a second Koru, which waits for this one to quit.
    static func openAnotherKoru() async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
    }

    // MARK: Resetting

    /// Does the reset the last Koru asked for. Runs first thing at launch, before AppKit, WebKit
    /// or the model open any file.
    static func finishPending() {
        #if DEBUG
        // Test runs have storage of their own; a reset is for the real one.
        if SmokeTest.isRequested || ExtensionCheck.isRequested { return }
        #endif
        let reset = Self.reset
        guard let request = reset.pending else { return }
        guard waitUntilQuit(request.processID) else {
            reset.cancel()
            problem = String(localized: "The Koru that was open didn't quit, so nothing was deleted. Quit it and try again.")
            return
        }
        ProxyPasswords.removeAll()
        UserDefaults.standard.removePersistentDomain(forName: reset.bundleID)
        let left = reset.wipe(keeping: request.updateChannel)
        guard !left.isEmpty else { return }
        let names = left.prefix(5).map(\.lastPathComponent).joined(separator: ", ")
        problem = String(localized: "Some files couldn't be deleted: \(names)")
    }

    /// Says so when the reset didn't go all the way.
    static func reportProblem() {
        guard let problem else { return }
        Self.problem = nil
        let alert = NSAlert()
        alert.messageText = String(localized: "Koru wasn't fully reset")
        alert.informativeText = problem
        alert.runModal()
    }

    /// False when that Koru still runs after 20 seconds.
    private static func waitUntilQuit(_ processID: Int32?) -> Bool {
        guard let processID, processID > 0 else { return true }
        let deadline = Date.now.addingTimeInterval(20)
        while isKoruRunning(processID) {
            guard Date.now < deadline else { return false }
            usleep(50_000)
        }
        return true
    }

    /// Asks the kernel first, then whether it's Koru: another app may have that number by now.
    private static func isKoruRunning(_ processID: Int32) -> Bool {
        // The sandbox may refuse the signal (EPERM) to a process that is there.
        guard processID != getpid(), kill(processID, 0) == 0 || errno == EPERM else { return false }
        return NSRunningApplication(processIdentifier: processID)?.bundleIdentifier == Bundle.main.bundleIdentifier
    }
}
