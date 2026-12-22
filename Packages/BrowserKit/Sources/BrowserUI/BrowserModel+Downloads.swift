import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Downloads go to the download folder (the Downloads folder unless one is chosen in Settings). The panel
/// (⌘T "Downloads", ⌥⌘L) lists them; every action is a command.
extension BrowserModel {
    func watchDownloads(of session: ProfileSession) {
        session.onDownload = { [weak self, unowned session] download, tab in
            guard let self else { return }
            // Known before the list changes, so a private download is never written to Downloads.json.
            let id = UUID()
            if session.isEphemeral { privateDownloads.insert(id) }
            // Agents download in the background, like everything they do, and never get a save panel.
            let byAgent = agents.activity.tabs.contains(tab)
            downloadManager.adopt(download, id: id, attended: !byAgent, profileID: session.profileID)
            if !byAgent { isShowingDownloads = true }
        }
    }

    func downloadsDidChange(_ list: DownloadList) {
        downloads = list
        downloadSpeed.record(list)
        DockProgress.shared.show(list.combinedProgress)
        let kept = DownloadList(items: list.items.filter { !privateDownloads.contains($0.id) })
        // Progress changes many times a second; the file only needs to know names and states.
        let key = kept.items.map { "\($0.id) \($0.state.rawValue) \($0.fileName)" }
        guard key != savedDownloadsKey else { return }
        savedDownloadsKey = key
        downloadsStore.save(kept, with: .shared)
    }

    public func showDownloads(_ visible: Bool) { isShowingDownloads = visible }

    /// Runs the `downloads.*` commands once for the user and agents (AR-02). Agents download in
    /// their own profile, so its sign-ins apply, get no panel, and see and touch only the downloads
    /// they started, never the user's or a private window's.
    func runDownloads(_ invocation: CommandInvocation, _ context: CommandContext) async throws -> CommandResult {
        let showPanel = !context.isAgent
        switch invocation.id {
        case .downloadsShow:
            isShowingDownloads.toggle()
        case .downloadsHide:
            isShowingDownloads = false
        case .downloadsList:
            let items = context.isAgent ? downloads.items.filter { agents.downloads.contains($0.id) } : downloads.items
            return try .json(items.map { DownloadInfo($0, secondsLeft: downloadSpeed.timeLeft(for: $0, at: Date())) })
        case .downloadsStart:
            let text = invocation.string("url") ?? ""
            guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
                throw CommandError.invalidValue("web address", text)
            }
            commandBar = nil
            let from = commandSession(context)
            let newID = UUID()
            if from.isEphemeral { privateDownloads.insert(newID) }
            if context.isAgent { agents.downloads.insert(newID) }
            guard let id = await downloadManager.start(url, using: from.downloadWebView, id: newID, attended: showPanel, profileID: from.profileID) else {
                throw CommandError.unavailable("The download didn't start.")
            }
            if showPanel { isShowingDownloads = true }
            return try .json(["id": id.uuidString])
        case .downloadsOpen:
            let item = try download(invocation.string("id"), context)
            guard item.state == .finished, let file = item.fileURL, FileManager.default.fileExists(atPath: file.path) else {
                throw CommandError.unavailable("\(item.fileName) isn't on disk.")
            }
            NSWorkspace.shared.open(file)
        case .downloadsReveal:
            let item = try download(invocation.string("id"), context)
            if let file = item.fileURL, FileManager.default.fileExists(atPath: file.path) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            } else {
                NSWorkspace.shared.open(downloadManager.folder)
            }
        case .downloadsCancel:
            let item = try download(invocation.string("id"), context)
            guard item.isActive else { throw CommandError.unavailable("\(item.fileName) isn't downloading.") }
            downloadManager.cancel(item.id)
        case .downloadsClear:
            // No "Are you sure?": it happens at once, and the toast's Undo puts the list back.
            let cleared = downloadManager.clearEnded()
            if showPanel, !cleared.isEmpty {
                let count = cleared.entries.count
                showUndoToast(count == 1 ? String(localized: "Download Cleared") : String(localized: "\(count) Downloads Cleared"),
                              symbol: "trash", actionName: String(localized: "Clear Downloads")) { [weak self] in
                    self?.downloadManager.restore(cleared)
                    self?.isShowingDownloads = true
                }
            }
        case .downloadsResume:
            let item = try download(invocation.string("id"), context)
            guard item.canResume else { throw CommandError.unavailable("\(item.fileName) isn't stopped.") }
            let continues = downloadManager.hasResumeData(item.id)
            let from = try retrySession(for: item, agentSession: context.isAgent ? agentSession : nil)
            commandBar = nil
            guard await downloadManager.resume(item.id, using: from.downloadWebView, attended: showPanel) else {
                throw CommandError.unavailable("\(item.fileName) can't start again: Koru has nothing to resume from and no web address to download it from.")
            }
            if showPanel { isShowingDownloads = true }
            return CommandResult(continues ? "Resuming \(item.fileName)." : "Downloading \(item.fileName) again from the start.")
        case .settingsDownloadFolder:
            if let path = invocation.string("path") { return try setDownloadFolder(path: path) }
            return try await chooseDownloadFolder()
        case .settingsAskWhereToSave:
            settings.asksWhereToSave = invocation.boolean("enabled") ?? !settings.asksWhereToSave
            return CommandResult(settings.asksWhereToSave
                ? "Each download asks where to save it."
                : "Downloads go straight to \(downloadManager.folder.path).")
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
        return CommandResult()
    }

    /// Lines for the command bar: one per download for open, reveal and cancel, and the current page.
    func downloadChoices(for id: CommandID) -> [CommandChoice] {
        func choice(_ item: Download) -> CommandChoice {
            CommandChoice(.string(item.id.uuidString), title: "\(item.fileName) · \(item.localizedStatus)", keywords: [item.fileName])
        }
        switch id {
        case .downloadsOpen: return downloads.items.filter { $0.state == .finished }.prefix(10).map(choice)
        case .downloadsReveal: return downloads.items.filter { $0.fileURL != nil }.prefix(10).map(choice)
        case .downloadsCancel: return downloads.active.map(choice)
        case .downloadsResume: return downloads.items.filter(\.canResume).prefix(10).map(choice)
        case .downloadsStart:
            guard let url = tabs.selected?.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return [] }
            return [CommandChoice(.string(url.absoluteString), title: String(localized: "This Page"), keywords: ["page", "save"])]
        default: return []
        }
    }

    // MARK: Where files go

    /// Points the download manager at the chosen folder, with the access its bookmark gives the sandboxed app.
    func applyDownloadLocation() {
        // A download still writing to the old folder keeps its access until the next launch.
        if downloads.active.isEmpty { downloadFolderAccess?.stopAccessingSecurityScopedResource() }
        downloadFolderAccess = nil
        guard let location = settings.downloadLocation else {
            downloadManager.folder = downloadManager.defaultFolder
            return
        }
        var folder = URL(fileURLWithPath: location.path, isDirectory: true)
        if let bookmark = location.bookmark {
            var isStale = false
            if let resolved = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale) {
                folder = resolved
                if resolved.startAccessingSecurityScopedResource() { downloadFolderAccess = resolved }
            }
        }
        // If the folder can't be written, the manager falls back to the Downloads folder.
        downloadManager.folder = folder
    }

    /// `settings.downloadFolder` with a path. Without a bookmark, the sandbox only allows folders Koru
    /// may already write to, like the Downloads folder; others must be chosen in the panel.
    private func setDownloadFolder(path raw: String) throws -> CommandResult {
        guard let path = DownloadLocation.folderPath(from: raw, home: Self.userHomePath) else {
            throw CommandError.invalidValue("absolute folder path", raw)
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        if isDefaultDownloadFolder(folder) {
            settings.downloadLocation = nil
            return CommandResult("Downloads go to \(downloadManager.defaultFolder.path).")
        }
        // The folder chosen in the panel before: keep its bookmark.
        if settings.downloadLocation?.path == path { return CommandResult("Downloads go to \(path).") }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue, Self.canWrite(in: folder) else {
            throw CommandError.unavailable(
                "Koru can't save in \(path): the folder doesn't exist or macOS doesn't let Koru write there. Choose it with Settings › General › Download Folder, so macOS gives Koru access."
            )
        }
        settings.downloadLocation = DownloadLocation(path: path)
        return CommandResult("Downloads go to \(path).")
    }

    /// `settings.downloadFolder` without a path: a folder panel, and a bookmark so access lasts across launches.
    private func chooseDownloadFolder() async throws -> CommandResult {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = downloadManager.folder
        panel.prompt = String(localized: "Choose")
        panel.message = String(localized: "Choose the folder Koru saves downloads in.")
        let window = NSApp.keyWindow
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        guard response == .OK, let folder = panel.url else { return CommandResult("Cancelled.") }
        if isDefaultDownloadFolder(folder) {
            settings.downloadLocation = nil
            return CommandResult("Downloads go to \(downloadManager.defaultFolder.path).")
        }
        let bookmark: Data
        do {
            bookmark = try folder.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        } catch {
            throw CommandError.unavailable("Koru couldn't keep access to \(folder.path): \(error.localizedDescription)")
        }
        settings.downloadLocation = DownloadLocation(path: folder.standardizedFileURL.path, bookmark: bookmark)
        return CommandResult("Downloads go to \(folder.path).")
    }

    /// The save panel for "Ask where to save each file". Nil when the user cancels.
    func askWhereToSave(_ suggested: URL) async -> URL? {
        let panel = NSSavePanel()
        panel.directoryURL = suggested.deletingLastPathComponent()
        panel.nameFieldStringValue = suggested.lastPathComponent
        panel.canCreateDirectories = true
        let window = NSApp.keyWindow
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        return response == .OK ? panel.url : nil
    }

    private func isDefaultDownloadFolder(_ folder: URL) -> Bool {
        folder.resolvingSymlinksInPath().standardizedFileURL.path == downloadManager.defaultFolder.resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// Writes and removes an empty file: the only sure way to know the sandbox lets Koru save there.
    private static func canWrite(in folder: URL) -> Bool {
        let probe = folder.appendingPathComponent(".koru-write-check-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: probe.path, contents: Data()) else { return false }
        try? FileManager.default.removeItem(at: probe)
        return true
    }

    /// The user's real home folder. In the sandbox `NSHomeDirectory()` is the app's container.
    private static var userHomePath: String {
        if let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir { return String(cString: directory) }
        return NSHomeDirectory()
    }

    /// Where a retry runs: the profile the file was downloaded in, so the same sign-ins apply; for an agent,
    /// its own profile. A private download only ever starts again in the private window, never with a
    /// profile's cookies, and never for an agent.
    private func retrySession(for item: Download, agentSession: ProfileSession?) throws -> ProfileSession {
        if privateDownloads.contains(item.id) {
            guard agentSession == nil else { throw CommandError.unavailable("\(item.fileName) was downloaded in a private window.") }
            guard let privateSession else {
                throw CommandError.unavailable("\(item.fileName) was downloaded in a private window that's now closed.")
            }
            return privateSession
        }
        if let agentSession { return agentSession }
        if let id = item.profileID, profiles.profile(id) != nil { return session(for: id) }
        return session(for: profiles.activeID)
    }

    /// The download a command names by id. Agents may name only the downloads they started.
    private func download(_ raw: String?, _ context: CommandContext) throws -> Download {
        if context.isAgent {
            guard let id = raw.flatMap({ UUID(uuidString: $0) }), agents.downloads.contains(id) else {
                throw CommandError.unavailable("Agents can only use the downloads they started.")
            }
        }
        guard let raw, let id = UUID(uuidString: raw), let item = downloads.item(id) else {
            throw CommandError.invalidValue("download id", raw ?? "")
        }
        return item
    }
}

/// What `downloads.list` returns.
struct DownloadInfo: Encodable {
    var id: UUID
    var fileName: String
    var state: String
    var status: String
    var receivedBytes: Int64
    var totalBytes: Int64?
    var fraction: Double?
    /// While running with a known size and speed: an estimate, rounded.
    var secondsLeft: Double?
    /// Failed or cancelled: `downloads.resume` starts it again.
    var canResume: Bool
    var path: String?
    var sourceURL: URL?
    var startedAt: Date

    init(_ item: Download, secondsLeft: TimeInterval? = nil) {
        id = item.id
        fileName = item.fileName
        state = item.state.rawValue
        status = item.statusText
        receivedBytes = item.receivedBytes
        totalBytes = item.totalBytes
        fraction = item.fraction
        self.secondsLeft = secondsLeft
        canResume = item.canResume
        path = item.fileURL?.path
        sourceURL = item.sourceURL
        startedAt = item.startedAt
    }
}

extension BrowserModel {
    static let downloadCommands = [
        CommandRunner([.downloadsShow, .downloadsHide, .downloadsList, .downloadsStart, .downloadsOpen, .downloadsReveal, .downloadsCancel, .downloadsClear, .downloadsResume, .settingsDownloadFolder, .settingsAskWhereToSave]) { model, invocation, source in
            try await model.runDownloads(invocation, model.commandContext(for: source))
        },
    ]
}
