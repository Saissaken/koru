import AppKit
import BrowserCore
import Darwin
import Foundation

/// `updates.rollback`: keeps a copy of Koru before each update installs, and puts it back when
/// an update goes wrong. Profiles, tabs and settings live outside the app, so they stay.
@MainActor
enum AppRollback {
    /// The build updates skip after going back, until a newer one is out.
    nonisolated static let skippedBuildKey = "KoruRollbackSkippedBuild"

    static var running: (build: String, version: String) {
        let info = Bundle.main.infoDictionary ?? [:]
        return (info["CFBundleVersion"] as? String ?? "0", info["CFBundleShortVersionString"] as? String ?? "0")
    }

    static var folder: URL { BrowserApplication.storageDirectory().appendingPathComponent(UpdateRollback.folderName, isDirectory: true) }
    static var infoFile: URL { BrowserApplication.storageDirectory().appendingPathComponent(UpdateRollback.infoFileName) }

    static var kept: UpdateRollback.KeptVersion? {
        guard let data = try? Data(contentsOf: infoFile) else { return nil }
        return try? JSONDecoder().decode(UpdateRollback.KeptVersion.self, from: data)
    }

    /// The version `goBack` would put back, if Koru kept one.
    static var goBackVersion: String? { UpdateRollback.target(running: running.build, kept: kept)?.version }

    /// Forgets the skipped build once a newer one runs.
    static func forgetSkipIfUpdated() {
        let defaults = UserDefaults.standard
        let left = defaults.string(forKey: skippedBuildKey)
        if UpdateRollback.stillSkipped(left, running: running.build) == nil { defaults.removeObject(forKey: skippedBuildKey) }
    }

    /// The version put back waits here until the one it replaces has quit, so they never share
    /// your profiles. Gives up after 20 seconds.
    static func waitForReplacedProcess() {
        #if DEBUG
        // Test runs have storage of their own; a handover is for the real one.
        if SmokeTest.isRequested { return }
        #endif
        guard let processID = UpdateRollback.takeHandover(in: BrowserApplication.storageDirectory()) else { return }
        _ = KoruProcess.waitUntilQuit(processID)
    }

    /// Copies the running app before an update replaces it, once per build. The copy is made
    /// beside the kept one and swapped in when complete, so a copy cut short never replaces it.
    static func keepRunningVersion() async {
        guard UpdateRollback.needsCopy(running: running.build, kept: kept) else { return }
        let source = Bundle.main.bundleURL
        let folder = folder
        let infoFile = infoFile
        let kept = UpdateRollback.KeptVersion(build: running.build, version: running.version, keptAt: .now)
        await Task.detached(priority: .utility) {
            let files = FileManager.default
            let fresh = folder.deletingLastPathComponent().appendingPathComponent(".\(folder.lastPathComponent).new", isDirectory: true)
            do {
                try? files.removeItem(at: fresh)
                try files.createDirectory(at: fresh, withIntermediateDirectories: true)
                try files.copyItem(at: source, to: fresh.appendingPathComponent(source.lastPathComponent))
                try? files.removeItem(at: infoFile)
                try? files.removeItem(at: folder)
                try files.moveItem(at: fresh, to: folder)
                try JSONEncoder().encode(kept).write(to: infoFile, options: .atomic)
            } catch {
                try? files.removeItem(at: fresh)
            }
        }.value
    }

    /// Puts the kept copy where Koru is, then opens it and quits this one. macOS asks once for
    /// the folder, since Koru can't change it otherwise.
    static func goBack(model: BrowserModel, window: NSWindow?) async throws -> CommandResult {
        let none = String(localized: "No earlier version is kept on this Mac. Koru keeps one from the next update on.")
        guard let target = UpdateRollback.target(running: running.build, kept: kept) else { throw CommandError.unavailable(none) }
        // Sparkle would install it over the version put back as this one quits.
        guard model.restartToUpdate == nil else {
            throw CommandError.unavailable(String(localized: "A newer update is ready. Restart to Update first; if it goes wrong too, go back from there."))
        }
        let app = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let copy = folder.appendingPathComponent(app.lastPathComponent)
        guard FileManager.default.fileExists(atPath: copy.path) else { throw CommandError.unavailable(none) }
        let parent = app.deletingLastPathComponent()
        guard let granted = await askForFolder(parent, version: target.version, window: window) else {
            return CommandResult(String(localized: "Koru stayed on this version."))
        }
        defer { granted.stopAccessingSecurityScopedResource() }
        let left = parent.appendingPathComponent(".\(app.lastPathComponent).left")
        do {
            try swap(app, with: copy, keeping: left)
        } catch {
            throw CommandError.unavailable(String(localized: "Koru couldn't go back: \(error.localizedDescription)"))
        }
        model.saveNow()
        let storage = BrowserApplication.storageDirectory()
        try? UpdateRollback.handOver(from: ProcessInfo.processInfo.processIdentifier, in: storage)
        // The version put back waits for this one, so this one never waits long for it.
        let quitAnyway = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { finishGoingBack(left: left) }
        }
        do {
            try await open(app)
        } catch {
            quitAnyway.cancel()
            UpdateRollback.cancelHandover(in: storage)
            // The version put back won't open: put this one back and stay.
            try? FileManager.default.removeItem(at: app)
            try? FileManager.default.moveItem(at: left, to: app)
            throw CommandError.unavailable(String(localized: "Koru couldn't open the earlier version, so it stayed on this one: \(error.localizedDescription)"))
        }
        finishGoingBack(left: left)
    }

    /// Skips the build left, forgets the kept copy, and quits without the quit dialog or anything
    /// else that would save over the version now starting, which waits for this process to end
    /// before it opens your profiles.
    private static func finishGoingBack(left: URL) -> Never {
        UserDefaults.standard.set(running.build, forKey: skippedBuildKey)
        try? FileManager.default.removeItem(at: left)
        try? FileManager.default.removeItem(at: infoFile)
        try? FileManager.default.removeItem(at: folder)
        exit(0)
    }

    /// Moves the running app aside to `left` and puts a copy of the kept one in its place.
    private static func swap(_ app: URL, with copy: URL, keeping left: URL) throws {
        let files = FileManager.default
        let staged = app.deletingLastPathComponent().appendingPathComponent(".\(app.lastPathComponent).previous")
        try? files.removeItem(at: staged)
        try? files.removeItem(at: left)
        try files.copyItem(at: copy, to: staged)
        // The copy was made by Koru; it's the same signed app, so it opens without the warning
        // for downloaded apps.
        var values = URLResourceValues()
        values.quarantineProperties = nil
        var stagedURL = staged
        try? stagedURL.setResourceValues(values)
        do {
            try files.moveItem(at: app, to: left)
            try files.moveItem(at: staged, to: app)
        } catch {
            if !files.fileExists(atPath: app.path) { try? files.moveItem(at: left, to: app) }
            try? files.removeItem(at: staged)
            throw error
        }
    }

    /// Opens the version now in place as a new process. It finds the handover and waits for this one.
    private static func open(_ app: URL) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }

    /// The folder Koru is in, chosen in an open panel: the only way a sandboxed app may write there.
    private static func askForFolder(_ folder: URL, version: String, window: NSWindow?) async -> URL? {
        let panel = NSOpenPanel()
        panel.directoryURL = folder
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Go Back")
        panel.message = String(localized: "To go back to Koru \(version), allow Koru to change the folder it's in.")
        let response = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        guard response == .OK, let chosen = panel.url,
              chosen.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path else { return nil }
        _ = chosen.startAccessingSecurityScopedResource()
        return chosen
    }
}
