import BrowserCore
import CoreServices
import Foundation
import WebKit

/// Saves WebKit downloads to the Downloads folder and reports their progress.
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

    /// Where files go. The user's Downloads folder unless a test says otherwise.
    public let folder: URL

    private var running: [ObjectIdentifier: (id: Download.ID, download: WKDownload, observation: NSKeyValueObservation)] = [:]

    public init(list: DownloadList = DownloadList(), folder: URL? = nil) {
        self.list = list
        self.folder = folder ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        super.init()
    }

    /// Takes over a download WebKit started from a page. `id` lets the caller know it before the list changes.
    public func adopt(_ download: WKDownload, id: Download.ID = UUID()) {
        let item = Download(id: id, fileName: "Download", sourceURL: download.originalRequest?.url)
        list.add(item)
        // Progress may change off the main thread: read it here, apply it on the main actor.
        let observation = download.progress.observe(\.fractionCompleted) { @Sendable [weak self] progress, _ in
            let received = progress.completedUnitCount
            let total = progress.totalUnitCount
            let manager = self
            Task { @MainActor in manager?.list.progress(item.id, received: received, total: total > 0 ? total : nil) }
        }
        running[ObjectIdentifier(download)] = (item.id, download, observation)
        download.delegate = self
        onStart?(item)
    }

    /// Downloads an address directly, in the given profile's data store so its sign-ins apply.
    @discardableResult
    public func start(_ url: URL, using webView: WKWebView, id: Download.ID = UUID()) async -> Download.ID? {
        // The delegate must be set inside the completion handler: WebKit asks it for a destination right
        // after, and a cached response comes back before an `await` would resume.
        await withCheckedContinuation { (continuation: CheckedContinuation<Download.ID?, Never>) in
            webView.startDownload(using: URLRequest(url: url)) { [weak self] download in
                MainActor.assumeIsolated {
                    guard let self else { return continuation.resume(returning: nil) }
                    self.adopt(download, id: id)
                    continuation.resume(returning: self.running[ObjectIdentifier(download)]?.id)
                }
            }
        }
    }

    public func cancel(_ id: Download.ID) {
        guard let entry = running.values.first(where: { $0.id == id }) else { return }
        entry.download.cancel { _ in }
        end(entry.download) { $0.cancel(id) }
    }

    /// Clears ended downloads from the list and returns them, for Undo.
    @discardableResult
    public func clearEnded() -> ClearedDownloads { list.clearEnded() }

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
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = DownloadNaming.unique(DownloadNaming.sanitized(suggestedFilename)) { candidate in
            fileManager.fileExists(atPath: folder.appendingPathComponent(candidate).path)
                // A download still running already owns its name.
                || list.active.contains { $0.id != id && $0.fileURL?.lastPathComponent == candidate }
        }
        let destination = folder.appendingPathComponent(name)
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
