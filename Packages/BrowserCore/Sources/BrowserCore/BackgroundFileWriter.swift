import Foundation

/// Writes files on a background queue, so saving never blocks the main thread.
///
/// Changes to one file coalesce: only the last one queued for it is written. Files are written in
/// the order they were first queued, each atomically. `flush()` writes everything still queued
/// before it returns, for quitting.
public final class BackgroundFileWriter: @unchecked Sendable {
    public enum Change: Equatable, Sendable {
        case write(Data)
        case remove
    }

    /// The writer the app's profiles share.
    public static let shared = BackgroundFileWriter(label: "com.saissaken.koru.save")

    private let queue: DispatchQueue
    private let lock = NSLock()
    // Guarded by `lock`.
    private var pending: [URL: Change] = [:]
    private var order: [URL] = []
    private var isScheduled = false

    public convenience init(label: String = "com.saissaken.koru.save") {
        self.init(queue: DispatchQueue(label: label, qos: .utility))
    }

    /// `queue` must be serial. Tests pass one they can suspend.
    init(queue: DispatchQueue) {
        self.queue = queue
    }

    /// Queues `data` for `url`, replacing anything still queued for it.
    public func write(_ data: Data, to url: URL) { enqueue(.write(data), for: url) }

    /// Queues the removal of `url`, replacing anything still queued for it.
    public func remove(_ url: URL) { enqueue(.remove, for: url) }

    /// What is still queued for `url`, if anything, so a store can read back a change it hasn't written yet.
    public func pendingChange(for url: URL) -> Change? {
        lock.lock()
        defer { lock.unlock() }
        return pending[url]
    }

    /// The changes waiting to be written, in the order they will be.
    public var pendingChanges: [(url: URL, change: Change)] {
        lock.lock()
        defer { lock.unlock() }
        return order.compactMap { url in pending[url].map { (url: url, change: $0) } }
    }

    /// Writes everything queued and waits for it. Call before the app quits.
    public func flush() {
        queue.sync { drain() }
    }

    /// Drops what's queued for files inside `directory` and waits for a write already running,
    /// so nothing lands there afterwards. Used before a profile's folder is deleted.
    public func discard(under directory: URL) {
        dropPending(under: directory)
        queue.sync {}
    }

    func dropPending(under directory: URL) {
        let prefix = directory.standardizedFileURL.path + "/"
        lock.lock()
        let dropped = Set(order.filter { $0.standardizedFileURL.path.hasPrefix(prefix) })
        order.removeAll { dropped.contains($0) }
        for url in dropped { pending[url] = nil }
        lock.unlock()
    }

    private func enqueue(_ change: Change, for url: URL) {
        lock.lock()
        if pending.updateValue(change, forKey: url) == nil { order.append(url) }
        let schedule = !isScheduled
        isScheduled = true
        lock.unlock()
        if schedule { queue.async { self.drain() } }
    }

    /// Runs on `queue`.
    private func drain() {
        lock.lock()
        let batch = order.compactMap { url in pending[url].map { (url, $0) } }
        pending = [:]
        order = []
        isScheduled = false
        lock.unlock()
        for (url, change) in batch { Self.apply(change, at: url) }
    }

    /// Failures go to `SaveProblems.shared`, which the app logs.
    private static func apply(_ change: Change, at url: URL) {
        let files = FileManager.default
        switch change {
        case .write(let data):
            do {
                try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            } catch {
                SaveProblems.shared.report(.write, url, error)
            }
        case .remove:
            guard files.fileExists(atPath: url.path) else { return }
            do { try files.removeItem(at: url) } catch { SaveProblems.shared.report(.remove, url, error) }
        }
    }
}
