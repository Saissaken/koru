import Foundation

/// Each tab's back and forward history, as WebKit saves it (opaque bytes), so Back still works
/// after Koru restarts, after a tab sleeps and after a closed tab is reopened.
/// Kept apart from `TabList` so the sidebar doesn't redraw every time a page changes.
public struct TabHistories: Codable, Hashable, Sendable {
    /// One tab's history above this size is dropped; the tab still reopens at its address.
    public static let maxBytesPerTab = 512 * 1024

    public private(set) var states: [Tab.ID: Data]

    public init(states: [Tab.ID: Data] = [:]) {
        self.states = states.filter { $0.value.count <= Self.maxBytesPerTab && !$0.value.isEmpty }
    }

    public subscript(id: Tab.ID) -> Data? {
        get { states[id] }
        set {
            if let newValue, !newValue.isEmpty, newValue.count <= Self.maxBytesPerTab {
                states[id] = newValue
            } else {
                states[id] = nil
            }
        }
    }

    /// Forgets tabs that are neither open nor reopenable.
    public mutating func keep(only ids: Set<Tab.ID>) {
        states = states.filter { ids.contains($0.key) }
    }

    public var isEmpty: Bool { states.isEmpty }
}

/// A profile's tab histories on disk: one raw file a tab, `TabHistory/<tab id>.bin`, so a save
/// writes only the tabs that changed. Before 2026-12 they were all in one `TabHistory.json`.
public struct TabHistoryFolder: Sendable {
    public let directory: URL
    /// The old single file, read once and replaced by the folder.
    public let legacyFile: URL

    public init(profileDirectory: URL) {
        directory = profileDirectory.appendingPathComponent("TabHistory", isDirectory: true)
        legacyFile = profileDirectory.appendingPathComponent("TabHistory.json")
    }

    public func url(for id: Tab.ID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".bin")
    }

    /// The tabs that have a file.
    public func storedIDs() -> Set<Tab.ID> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return Set(names.compactMap { name in
            guard name.hasSuffix(".bin") else { return nil }
            return UUID(uuidString: String(name.dropLast(4)))
        })
    }

    public func load(_ id: Tab.ID) -> Data? {
        guard let data = try? Data(contentsOf: url(for: id)), !data.isEmpty, data.count <= TabHistories.maxBytesPerTab else { return nil }
        return data
    }

    /// The histories in the old `TabHistory.json`, if it's still there.
    public func loadLegacy() -> TabHistories? {
        guard FileManager.default.fileExists(atPath: legacyFile.path) else { return nil }
        return JSONFileStore<TabHistories>(url: legacyFile).load()
    }
}

/// The tab histories a profile holds in memory, which of them still need writing, and which
/// tabs have a file. Tabs' files are read only when their page is first created.
public struct TabHistoryJournal: Sendable {
    public let folder: TabHistoryFolder
    private let writer: BackgroundFileWriter
    private var states = TabHistories()
    /// Tabs with a file on disk, or one queued.
    public private(set) var stored: Set<Tab.ID> = []
    /// Tabs whose state in memory differs from their file.
    public private(set) var unsaved: Set<Tab.ID> = []

    /// `readsSaved`: false for a profile that starts from a backup, with nothing on disk yet.
    /// Moves an old `TabHistory.json` to per-tab files, once.
    public init(folder: TabHistoryFolder, writer: BackgroundFileWriter, readsSaved: Bool = true) {
        self.folder = folder
        self.writer = writer
        guard readsSaved else { return }
        stored = folder.storedIDs()
        if let legacy = folder.loadLegacy() {
            states = legacy
            for (id, data) in legacy.states { writer.write(data, to: folder.url(for: id)) }
            stored.formUnion(legacy.states.keys)
        }
        // Removed after the per-tab files are written (the writer keeps the order).
        if FileManager.default.fileExists(atPath: folder.legacyFile.path) { writer.remove(folder.legacyFile) }
    }

    /// A tab's saved history, read from its file the first time it's asked for.
    public mutating func state(for id: Tab.ID) -> Data? {
        if let state = states[id] { return state }
        guard stored.contains(id), !unsaved.contains(id), let data = folder.load(id) else { return nil }
        states[id] = data
        return data
    }

    /// Records a page's current history. Nothing (a page that never loaded) keeps the last one.
    public mutating func capture(_ state: Data?, for id: Tab.ID) {
        guard let state else { return }
        let old = states[id]
        states[id] = state
        if states[id] != old { unsaved.insert(id) }
    }

    /// Drops a tab's history, so it opens fresh on its address (a pinned tab going back to its page).
    public mutating func forget(_ id: Tab.ID) {
        states[id] = nil
        unsaved.insert(id)
    }

    /// Queues the files of tabs that changed and removes those of tabs that can't come back.
    public mutating func save(keeping ids: Set<Tab.ID>) {
        for id in unsaved where ids.contains(id) {
            if let data = states[id] {
                writer.write(data, to: folder.url(for: id))
                stored.insert(id)
            } else if stored.remove(id) != nil {
                writer.remove(folder.url(for: id))
            }
        }
        unsaved = []
        for id in stored where !ids.contains(id) { writer.remove(folder.url(for: id)) }
        stored.formIntersection(ids)
        states.keep(only: ids)
    }
}
