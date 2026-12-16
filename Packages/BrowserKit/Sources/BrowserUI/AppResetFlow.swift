import AppKit
import BrowserCore
import WebKit

/// "Reset Koru": asks, quits, and the next launch deletes everything before it loads anything.
/// See `AppReset` for why it takes a relaunch.
@MainActor
enum AppResetFlow {
    /// `app.reset`. Asks first; on yes, opens a fresh copy of the app and quits this one.
    static func confirmAndRelaunch(storage: URL) async throws -> CommandResult {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = String(localized: "Reset Koru?")
        alert.informativeText = String(localized: """
            Koru will quit, delete everything it keeps on this Mac and open again like a new install:

            • Tabs, history and favorites
            • All profiles, with their sign-ins, cookies and website data
            • Settings and keyboard shortcuts
            • Connected agents and site rules

            Files you downloaded stay where they are. This can't be undone.
            """)
        let resetButton = alert.addButton(withTitle: String(localized: "Reset and Relaunch"))
        resetButton.hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        NSApp.activate()
        let response: NSApplication.ModalResponse
        if let window = NSApp.keyWindow {
            response = await alert.beginSheetModal(for: window)
        } else {
            response = alert.runModal()
        }
        guard response == .alertFirstButtonReturn else { return CommandResult("Cancelled.") }

        let reset = AppReset(storage: storage)
        try reset.request(processID: ProcessInfo.processInfo.processIdentifier)
        do {
            // A second instance starts now and waits for this one to quit before deleting anything.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            configuration.activates = true
            _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        } catch {
            reset.cancel()
            throw error
        }
        NSApp.terminate(nil)
        return CommandResult("Resetting Koru.")
    }

    /// Finishes a reset asked for before the last quit. Runs at launch, before the model reads its files.
    static func finishPending(storage: URL) async {
        let reset = AppReset(storage: storage)
        guard let request = reset.pending else { return }
        await waitUntilQuit(request.processID)
        // Every profile's cookies, sign-ins, caches and local storage.
        let identifiers = await withCheckedContinuation { continuation in
            WKWebsiteDataStore.fetchAllDataStoreIdentifiers { continuation.resume(returning: $0) }
        }
        for id in identifiers {
            try? await WKWebsiteDataStore.remove(forIdentifier: id)
        }
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        URLCache.shared.removeAllCachedResponses()
        let bundleID = Bundle.main.bundleIdentifier ?? "Koru"
        UserDefaults.standard.removePersistentDomain(forName: bundleID)
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(bundleID, isDirectory: true)
        // If a file can't be deleted, the marker stays and the next launch tries again.
        try? reset.wipe(alsoDeleting: [caches])
    }

    /// The old copy saves its tabs while quitting; wait for that so they don't come back.
    private static func waitUntilQuit(_ processID: Int32) async {
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline,
              let old = NSRunningApplication(processIdentifier: processID),
              old.bundleIdentifier == Bundle.main.bundleIdentifier,
              old.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              !old.isTerminated {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
