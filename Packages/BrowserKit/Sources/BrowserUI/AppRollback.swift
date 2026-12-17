import AppKit
import BrowserCore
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

    /// Copies the running app before an update replaces it. The description is written last,
    /// so a copy cut short is never offered.
    static func keepRunningVersion() {
        let source = Bundle.main.bundleURL
        let folder = folder
        let infoFile = infoFile
        let kept = UpdateRollback.KeptVersion(build: running.build, version: running.version, keptAt: .now)
        Task.detached(priority: .utility) {
            let files = FileManager.default
            let copy = folder.appendingPathComponent(source.lastPathComponent)
            do {
                try? files.removeItem(at: infoFile)
                try? files.removeItem(at: folder)
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                try files.copyItem(at: source, to: copy)
                try JSONEncoder().encode(kept).write(to: infoFile, options: .atomic)
            } catch {
                try? files.removeItem(at: folder)
            }
        }
    }

    /// Puts the kept copy where Koru is, then opens it. macOS asks once for the folder, since
    /// Koru can't change its own folder otherwise.
    static func goBack(model: BrowserModel, window: NSWindow?) async throws -> CommandResult {
        guard let target = UpdateRollback.target(running: running.build, kept: kept) else {
            throw CommandError.unavailable(String(localized: "No earlier version is kept on this Mac. Koru keeps one from the next update on."))
        }
        let app = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let copy = folder.appendingPathComponent(app.lastPathComponent)
        guard FileManager.default.fileExists(atPath: copy.path) else {
            throw CommandError.unavailable(String(localized: "No earlier version is kept on this Mac. Koru keeps one from the next update on."))
        }
        guard let granted = await askForFolder(app.deletingLastPathComponent(), version: target.version, window: window) else {
            return CommandResult(String(localized: "Koru stayed on this version."))
        }
        defer { granted.stopAccessingSecurityScopedResource() }
        let staged = app.deletingLastPathComponent().appendingPathComponent(".\(app.lastPathComponent).previous")
        do {
            try? FileManager.default.removeItem(at: staged)
            try FileManager.default.copyItem(at: copy, to: staged)
            _ = try FileManager.default.replaceItemAt(app, withItemAt: staged)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw CommandError.unavailable(String(localized: "Koru couldn't go back: \(error.localizedDescription)"))
        }
        UserDefaults.standard.set(running.build, forKey: skippedBuildKey)
        try? FileManager.default.removeItem(at: infoFile)
        try? FileManager.default.removeItem(at: folder)
        model.saveNow()
        relaunch(app)
        return CommandResult(String(localized: "Going back to Koru \(target.version)…"))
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

    /// Opens the app that's now in place, then quits this one.
    private static func relaunch(_ app: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}
