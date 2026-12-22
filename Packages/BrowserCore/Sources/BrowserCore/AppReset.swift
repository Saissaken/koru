import Foundation

/// `app.reset`: starts Koru over like a new install.
///
/// A running Koru can't delete its own data: open pages hold their website data, and quitting saves
/// the tabs again. So the running app writes a marker beside its storage and quits; the next launch
/// sees it and deletes everything before it reads any of it. Pure file work, so it's checked on Linux.
public struct AppReset: Sendable {
    /// What the next launch needs to know.
    public struct Request: Codable, Equatable, Sendable {
        /// The Koru that asked: the next one waits until it's gone.
        public var processID: Int32?
        /// Kept, so someone on nightly builds isn't left without updates.
        public var updateChannel: UpdateChannel

        public init(processID: Int32?, updateChannel: UpdateChannel) {
            self.processID = processID
            self.updateChannel = updateChannel
        }
    }

    /// The Library folder Koru saves in. Sandboxed, it's the one in the app's own container.
    public let library: URL
    public let bundleID: String
    /// Whether everything in `library` is Koru's (sandboxed), or other apps' files are there too.
    public let ownsLibrary: Bool

    public init(library: URL, bundleID: String, ownsLibrary: Bool) {
        self.library = library
        self.bundleID = bundleID
        self.ownsLibrary = ownsLibrary
    }

    /// Profiles, tabs, history, settings, agents and features' files.
    public var storage: URL {
        library.appendingPathComponent("Application Support", isDirectory: true).appendingPathComponent(bundleID, isDirectory: true)
    }

    /// The folders a reset empties: the storage, website and extension data (`WebKit`), and caches.
    public var folders: [URL] {
        let system = ["WebKit", "Caches", "HTTPStorages"].map { library.appendingPathComponent($0, isDirectory: true) }
        guard ownsLibrary else { return [storage] + system.map { $0.appendingPathComponent(bundleID, isDirectory: true) } }
        return [storage] + system + ["Cookies", "Saved Application State"].map { library.appendingPathComponent($0, isDirectory: true) }
    }

    /// Beside the storage, not inside it, so a reset cut short is finished by the next launch.
    public var markerURL: URL {
        storage.deletingLastPathComponent().appendingPathComponent("\(bundleID).reset.json")
    }

    private var marker: JSONFileStore<Request> { JSONFileStore(url: markerURL) }

    /// The reset the next launch has to do, if one was asked for.
    public var pending: Request? { marker.load() }

    public func request(_ request: Request) throws { try marker.save(request) }

    /// Forgets a reset that was asked for. Nothing is deleted.
    public func cancel() { try? FileManager.default.removeItem(at: markerURL) }

    /// Empties every folder, saves first-run settings with the update channel, and forgets the
    /// request. Returns what couldn't be deleted. The request goes even then: a file that never
    /// goes must not erase Koru again at every launch.
    public func wipe(keeping channel: UpdateChannel) -> [URL] {
        var left = emptyFolders()
        // WebKit's helpers may still be closing files of the Koru that just quit.
        for _ in 0..<5 where !left.isEmpty {
            Thread.sleep(forTimeInterval: 0.2)
            left = emptyFolders()
        }
        var settings = BrowserSettings()
        settings.updateChannel = channel
        try? JSONFileStore<BrowserSettings>(url: storage.appendingPathComponent("Settings.json")).save(settings)
        cancel()
        return left
    }

    private func emptyFolders() -> [URL] {
        let files = FileManager.default
        var left: [URL] = []
        for folder in folders where files.fileExists(atPath: folder.path) {
            guard let items = try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
                left.append(folder)
                continue
            }
            for item in items {
                do { try files.removeItem(at: item) } catch { left.append(item) }
            }
        }
        return left
    }
}

extension CommandID {
    public static let appReset: CommandID = "app.reset"
}

extension CommandCatalog {
    static let appResetCommands: [CommandDescriptor] = [
        .init(.appReset, title: "Reset Koru",
              summary: "Deletes everything Koru keeps on this Mac (profiles, tabs, history, sign-ins, website data, extensions, settings) and opens it again like a new install. Asks first. Downloaded files stay.",
              keywords: ["factory reset", "start over", "clean install", "fresh", "erase", "wipe", "delete all data", "defaults"],
              symbol: "arrow.counterclockwise.circle", availableToAgents: false, isDestructive: true),
    ]
}
