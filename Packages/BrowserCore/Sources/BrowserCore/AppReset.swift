import Foundation

/// Resetting Koru to a clean install.
///
/// The running app can't delete its own data safely: open pages hold their website data and
/// quitting saves the tabs again. So a reset is two steps. The running app writes a marker next to
/// its storage folder and quits; the next launch sees the marker, waits until the old process is
/// gone, deletes everything and only then starts. If the relaunch never happens, the next launch
/// by hand still finishes the reset.
public struct AppReset: Sendable {
    /// What the marker records: which process asked, so the next launch can wait for it to quit.
    public struct Request: Codable, Equatable, Sendable {
        public var processID: Int32
        public var requestedAt: Date

        public init(processID: Int32, requestedAt: Date = Date()) {
            self.processID = processID
            self.requestedAt = requestedAt
        }
    }

    /// The folder with tabs, history, favorites, profiles, settings and shortcuts.
    public let storage: URL

    public init(storage: URL) {
        self.storage = storage
    }

    /// Next to the storage folder, not inside it, so deleting the folder doesn't lose it halfway.
    public var markerURL: URL {
        storage.deletingLastPathComponent().appendingPathComponent(storage.lastPathComponent + ".reset-pending.json")
    }

    private var marker: JSONFileStore<Request> { JSONFileStore(url: markerURL) }

    /// Asks the next launch to start from a clean install.
    public func request(processID: Int32) throws {
        try marker.save(Request(processID: processID))
    }

    /// The reset the next launch has to finish, if one was asked for.
    public var pending: Request? {
        marker.load()
    }

    /// Deletes the storage folder and any other folders given, then the marker. Folders that don't
    /// exist are fine. The marker stays when something can't be deleted, so the next launch tries again.
    public func wipe(alsoDeleting others: [URL] = []) throws {
        let files = FileManager.default
        for folder in [storage] + others where files.fileExists(atPath: folder.path) {
            try files.removeItem(at: folder)
        }
        if files.fileExists(atPath: markerURL.path) {
            try files.removeItem(at: markerURL)
        }
    }

    /// Cancels a reset that was asked for but not done yet.
    public func cancel() {
        try? FileManager.default.removeItem(at: markerURL)
    }
}
