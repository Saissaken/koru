import BrowserCore
import CoreServices
import Foundation
import os
import WebKit

/// Saves WebKit downloads to the download folder (the Downloads folder unless one is chosen), resumes them and reports their progress.
/// One per app: every page and profile hands its downloads here.
@MainActor
public final class DownloadManager: NSObject {
    /// Called on every change: a new download, progress, the end.
    public var onChange: ((DownloadList) -> Void)?
    /// Whether Finder may record where a finished file came from. False for private browsing.
    public var recordsWhereFrom: (Download.ID) -> Bool = { _ in true }
    /// Called when a download starts, so the UI can show it.
    public var onStart: ((Download) -> Void)?

    public private(set) var list: DownloadList {
        didSet { if list != oldValue { onChange?(list) } }
    }

    /// The user's Downloads folder, or the one a test gives. Used when no other folder is set or it can't be written.
    public let defaultFolder: URL
    /// Where files go: the folder chosen in Settings, or `defaultFolder`.
    public var folder: URL
    /// Asks where to save each file, starting in `folder`. Returns nil when the user cancels.
    /// Without it, or when `asksWhereToSave` is off, files go straight to `folder`.
    public var chooseDestination: (@MainActor (URL) async -> URL?)?
    public var asksWhereToSave = false

    private var running: [ObjectIdentifier: (id: Download.ID, download: WKDownload, observation: NSKeyValueObservation)] = [:]
    /// What WebKit kept of failed and cancelled downloads, to resume them. Only for this launch.
    private var resumeData: [Download.ID: Data] = [:]
    /// Downloads nobody is watching, like an agent's: they never open a save panel.
    private var unattended: Set<Download.ID> = []

    public init(list: DownloadList = DownloadList(), folder: URL? = nil) {
        self.list = list
        let defaultFolder = folder ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        self.defaultFolder = defaultFolder
        self.folder = defaultFolder
        super.init()
    }

    /// Takes over a download WebKit started from a page. `id` lets the caller know it before the list
    /// changes. `attended` is false for agents: no save panel then. `profileID` is where it was
    /// downloaded, so Retry uses the same sign-ins.
    public func adopt(_ download: WKDownload, id: Download.ID = UUID(), attended: Bool = true, profileID: UUID? = nil) {
        let item = Download(id: id, fileName: "Download", sourceURL: download.originalRequest?.url, profileID: profileID)
        list.add(item)
        if !attended { unattended.insert(item.id) }
        track(download, as: item.id)
        onStart?(item)
    }

    /// Follows a download's progress and becomes its delegate.
    private func track(_ download: WKDownload, as id: Download.ID) {
        // Progress may change off the main thread: read it here, apply it on the main actor.
        // Only about 4 reports a second go on (`DownloadProgressPace`); the rest never wake the main thread.
        let pace = OSAllocatedUnfairLock(initialState: DownloadProgressPace())
        let observation = download.progress.observe(\.fractionCompleted) { @Sendable [weak self] progress, _ in
            let received = progress.completedUnitCount
            let total = progress.totalUnitCount
            let now = ProcessInfo.processInfo.systemUptime
            let complete = total > 0 && received >= total
            guard pace.withLock({ $0.passes(at: now, complete: complete) }) else { return }
            let manager = self
            Task { @MainActor in manager?.list.progress(id, received: received, total: total > 0 ? total : nil) }
        }
        running[ObjectIdentifier(download)] = (id, download, observation)
        download.delegate = self
    }

    /// Downloads an address directly, in the given profile's data store so its sign-ins apply.
    @discardableResult
    public func start(_ url: URL, using webView: WKWebView, id: Download.ID = UUID(), attended: Bool = true, profileID: UUID? = nil) async -> Download.ID? {
        // The delegate must be set inside the completion handler: WebKit asks it for a destination right
        // after, and a cached response comes back before an `await` would resume.
        await withCheckedContinuation { (continuation: CheckedContinuation<Download.ID?, Never>) in
            webView.startDownload(using: URLRequest(url: url)) { [weak self] download in
                MainActor.assumeIsolated {
                    guard let self else { return continuation.resume(returning: nil) }
                    self.adopt(download, id: id, attended: attended, profileID: profileID)
                    continuation.resume(returning: self.running[ObjectIdentifier(download)]?.id)
                }
            }
        }
    }

    public func cancel(_ id: Download.ID) {
        guard let entry = running.values.first(where: { $0.id == id }) else { return }
        // Keep what WebKit hands back, so Resume continues where it stopped.
        entry.download.cancel { @Sendable [weak self] data in
            guard let data else { return }
            let manager = self
            Task { @MainActor in
                if manager?.list.item(id)?.canResume == true { manager?.resumeData[id] = data }
            }
        }
        end(entry.download) { $0.cancel(id) }
    }

    /// Whether `resume` continues where the download stopped, rather than starting over.
    public func hasResumeData(_ id: Download.ID) -> Bool { resumeData[id] != nil }

    /// Starts a failed or cancelled download again: from where it stopped when WebKit kept resume data,
    /// otherwise from its address, using the given web view's data store so its sign-ins apply.
    /// Returns false when there's nothing to resume from.
    @discardableResult
    public func resume(_ id: Download.ID, using webView: WKWebView, attended: Bool = true) async -> Bool {
        guard let item = list.item(id), item.canResume else { return false }
        if attended { unattended.remove(id) } else { unattended.insert(id) }
        if let data = resumeData.removeValue(forKey: id) {
            // As in `start`, the delegate must be set inside the completion handler.
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                webView.resumeDownload(fromResumeData: data) { [weak self] download in
                    MainActor.assumeIsolated {
                        if let self {
                            self.list.restart(id, keepingBytes: true)
                            self.track(download, as: id)
                        }
                        continuation.resume()
                    }
                }
            }
            return true
        }
        guard let url = item.sourceURL, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return false }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            webView.startDownload(using: URLRequest(url: url)) { [weak self] download in
                MainActor.assumeIsolated {
                    if let self {
                        self.list.restart(id, keepingBytes: false)
                        self.track(download, as: id)
                    }
                    continuation.resume()
                }
            }
        }
        return true
    }

    /// Clears ended downloads from the list and returns them, for Undo.
    @discardableResult
    public func clearEnded() -> ClearedDownloads {
        let cleared = list.clearEnded()
        resumeData = resumeData.filter { list.item($0.key) != nil }
        unattended = unattended.filter { list.item($0) != nil }
        return cleared
    }

    /// Puts cleared downloads back in the list (Undo).
    public func restore(_ cleared: ClearedDownloads) { list.restore(cleared) }

    private func id(of download: WKDownload) -> Download.ID? { running[ObjectIdentifier(download)]?.id }

    private func end(_ download: WKDownload, _ change: (inout DownloadList) -> Void) {
        running[ObjectIdentifier(download)]?.observation.invalidate()
        running[ObjectIdentifier(download)] = nil
        change(&list)
    }
}

extension DownloadManager: WKDownloadDelegate {
    public func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        guard let id = id(of: download) else { return nil }
        let fileManager = FileManager.default
        // A chosen folder that's gone or no longer writable falls back to the Downloads folder.
        let preferred = self.folder
        try? fileManager.createDirectory(at: preferred, withIntermediateDirectories: true)
        let usable = preferred == defaultFolder || fileManager.isWritableFile(atPath: preferred.path)
        let folder = usable ? preferred : defaultFolder
        if !usable { try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true) }
        var name = DownloadNaming.unique(DownloadNaming.sanitized(suggestedFilename)) { candidate in
            fileManager.fileExists(atPath: folder.appendingPathComponent(candidate).path)
                // A download still running already owns its name.
                || list.active.contains { $0.id != id && $0.fileURL?.lastPathComponent == candidate }
        }
        var destination = folder.appendingPathComponent(name)
        if asksWhereToSave, !unattended.contains(id), let chooseDestination {
            guard let chosen = await chooseDestination(destination) else {
                // Cancelled in the panel: WebKit drops the download when we return nil.
                end(download) { $0.cancel(id) }
                return nil
            }
            // The save panel already asked before replacing a file; WebKit won't overwrite one.
            if fileManager.fileExists(atPath: chosen.path) { try? fileManager.removeItem(at: chosen) }
            destination = chosen
            name = chosen.lastPathComponent
        }
        // The download may have been cancelled while the panel was open.
        guard self.id(of: download) == id else { return nil }
        let expected = response.expectedContentLength
        list.update(id) { item in
            item.fileName = name
            item.fileURL = destination
            if item.sourceURL == nil { item.sourceURL = response.url }
            if expected > 0 { item.totalBytes = expected }
        }
        return destination
    }

    public func downloadDidFinish(_ download: WKDownload) {
        guard let id = id(of: download) else { return }
        // Small files finish before the progress reports any bytes: take the size from the file.
        let file = list.item(id)?.fileURL
        let size = file.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? NSNumber }?.int64Value
        // A private download keeps its quarantine flag, but not its address: macOS copies that into
        // its quarantine history on disk. Credentials in the link never go there either.
        let source = recordsWhereFrom(id) ? list.item(id)?.whereFrom.flatMap(URL.init(string:)) : nil
        if let file { Self.quarantine(file, from: source) }
        end(download) { list in
            if let size { list.progress(id, received: size, total: size) }
            list.finish(id)
        }
        if let file { Self.markFinished(file, whereFrom: recordsWhereFrom(id) ? list.item(id)?.whereFrom : nil) }
    }

    /// Finder shows where the file came from (Get Info › Where from), and the Dock's Downloads
    /// stack bounces, as with Safari.
    private static func markFinished(_ file: URL, whereFrom: String?) {
        if let whereFrom, let data = try? PropertyListSerialization.data(fromPropertyList: [whereFrom], format: .binary, options: 0) {
            _ = data.withUnsafeBytes { bytes in
                setxattr(file.path, "com.apple.metadata:kMDItemWhereFroms", bytes.baseAddress, bytes.count, 0, 0)
            }
        }
        DistributedNotificationCenter.default().post(name: Notification.Name("com.apple.DownloadFileFinished"),
                                                     object: file.resolvingSymlinksInPath().path)
    }

    public func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        guard let id = id(of: download) else { return }
        let cancelled = (error as NSError).code == NSURLErrorCancelled
        end(download) { cancelled ? $0.cancel(id) : $0.fail(id, reason: error.localizedDescription) }
        if let resumeData { self.resumeData[id] = resumeData }
    }
}

extension DownloadManager {
    /// Marks a downloaded file as coming from the web, so macOS checks it with Gatekeeper and asks
    /// before it opens an app, a script or an installer from it.
    static func quarantine(_ file: URL, from source: URL?) {
        var properties: [String: Any] = [
            kLSQuarantineAgentNameKey as String: "Koru",
            kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String,
        ]
        if let source, source.scheme?.lowercased().hasPrefix("http") == true {
            properties[kLSQuarantineDataURLKey as String] = source
        }
        var values = URLResourceValues()
        values.quarantineProperties = properties
        var target = file
        try? target.setResourceValues(values)
    }
}
