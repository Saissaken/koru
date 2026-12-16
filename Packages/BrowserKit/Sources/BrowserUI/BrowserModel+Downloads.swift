import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Downloads go to the Downloads folder. The panel (⌘T "Downloads", ⌥⌘L) lists them; every action is a command.
extension BrowserModel {
    func watchDownloads(of session: ProfileSession) {
        session.onDownload = { [weak self, unowned session] download, tab in
            guard let self else { return }
            // Known before the list changes, so a private download is never written to Downloads.json.
            let id = UUID()
            if session.isEphemeral { privateDownloads.insert(id) }
            downloadManager.adopt(download, id: id)
            // Agents download in the background, like everything they do.
            if !agent.tabs.contains(tab) { isShowingDownloads = true }
        }
    }

    func downloadsDidChange(_ list: DownloadList) {
        downloads = list
        DockProgress.shared.show(list.combinedProgress)
        let kept = DownloadList(items: list.items.filter { !privateDownloads.contains($0.id) })
        // Progress changes many times a second; the file only needs to know names and states.
        let key = kept.items.map { "\($0.id) \($0.state.rawValue) \($0.fileName)" }
        guard key != savedDownloadsKey else { return }
        savedDownloadsKey = key
        try? downloadsStore.save(kept)
    }

    public func showDownloads(_ visible: Bool) { isShowingDownloads = visible }

    /// Runs the `downloads.*` commands. Agents pass their own profile, so its sign-ins apply, and no panel.
    func runDownloads(_ invocation: CommandInvocation, in profileSession: ProfileSession? = nil, showPanel: Bool = true) async throws -> CommandResult {
        switch invocation.id {
        case .downloadsShow:
            isShowingDownloads.toggle()
        case .downloadsHide:
            isShowingDownloads = false
        case .downloadsList:
            return try .json(downloads.items.map(DownloadInfo.init))
        case .downloadsStart:
            let text = invocation.string("url") ?? ""
            guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
                throw CommandError.invalidValue("web address", text)
            }
            commandBar = nil
            let from = profileSession ?? session
            let newID = UUID()
            if from.isEphemeral { privateDownloads.insert(newID) }
            guard let id = await downloadManager.start(url, using: from.downloadWebView, id: newID) else {
                throw CommandError.unavailable("The download didn't start.")
            }
            if showPanel { isShowingDownloads = true }
            return try .json(["id": id.uuidString])
        case .downloadsOpen:
            let item = try download(invocation.string("id"))
            guard item.state == .finished, let file = item.fileURL, FileManager.default.fileExists(atPath: file.path) else {
                throw CommandError.unavailable("\(item.fileName) isn't on disk.")
            }
            NSWorkspace.shared.open(file)
        case .downloadsReveal:
            let item = try download(invocation.string("id"))
            if let file = item.fileURL, FileManager.default.fileExists(atPath: file.path) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            } else {
                NSWorkspace.shared.open(downloadManager.folder)
            }
        case .downloadsCancel:
            let item = try download(invocation.string("id"))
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
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
        return CommandResult()
    }

    /// Lines for the command bar: one per download for open, reveal and cancel, and the current page.
    func downloadChoices(for id: CommandID) -> [CommandChoice] {
        func choice(_ item: Download) -> CommandChoice {
            CommandChoice(.string(item.id.uuidString), title: "\(item.fileName) · \(item.statusText)", keywords: [item.fileName])
        }
        switch id {
        case .downloadsOpen: return downloads.items.filter { $0.state == .finished }.prefix(10).map(choice)
        case .downloadsReveal: return downloads.items.filter { $0.fileURL != nil }.prefix(10).map(choice)
        case .downloadsCancel: return downloads.active.map(choice)
        case .downloadsStart:
            guard let url = tabs.selected?.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return [] }
            return [CommandChoice(.string(url.absoluteString), title: String(localized: "This Page"), keywords: ["page", "save"])]
        default: return []
        }
    }

    private func download(_ raw: String?) throws -> Download {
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
    var path: String?
    var sourceURL: URL?
    var startedAt: Date

    init(_ item: Download) {
        id = item.id
        fileName = item.fileName
        state = item.state.rawValue
        status = item.statusText
        receivedBytes = item.receivedBytes
        totalBytes = item.totalBytes
        fraction = item.fraction
        path = item.fileURL?.path
        sourceURL = item.sourceURL
        startedAt = item.startedAt
    }
}
