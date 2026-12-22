import BrowserCore
import Foundation
import Observation

/// Pages visited in one profile, kept only on this Mac in its History.json (AR-09). Read in the
/// background at launch, so `entries` is briefly empty; whatever must see all of it calls `loaded()`.
/// A private window's history is never read or written.
@MainActor
@Observable
final class ProfileHistory {
    private(set) var entries = BrowsingHistory()
    /// History.json was read, or there's none to read (a private session, a cleared history).
    @ObservationIgnored private var isLoaded: Bool
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Visits recorded before History.json was read, recorded again on top of it.
    @ObservationIgnored private var visitsWhileLoading: [(url: URL, title: String, date: Date)] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let store: JSONFileStore<BrowsingHistory>
    @ObservationIgnored private let writer: BackgroundFileWriter
    @ObservationIgnored private let isEphemeral: Bool

    init(directory: URL, isEphemeral: Bool, writer: BackgroundFileWriter) {
        store = JSONFileStore(url: directory.appendingPathComponent("History.json"), prettyPrinted: false)
        self.writer = writer
        self.isEphemeral = isEphemeral
        isLoaded = isEphemeral
    }

    /// Reads History.json off the main thread, so launch doesn't decode up to 5,000 pages before
    /// the first window (docs/audits/PERFORMANCE_AUDIT.md, P15).
    func startLoading() {
        guard !isLoaded else { return }
        let store = store
        loadTask = Task { [weak self] in
            let loaded = await Task.detached(priority: .userInitiated) { store.load() }.value
            guard !Task.isCancelled else { return }
            self?.finishLoading(loaded)
        }
    }

    private func finishLoading(_ loaded: BrowsingHistory?) {
        guard !isLoaded else { return }
        isLoaded = true
        loadTask?.cancel()
        loadTask = nil
        var full = loaded ?? BrowsingHistory()
        for visit in visitsWhileLoading { full.record(visit.url, title: visit.title, at: visit.date) }
        visitsWhileLoading = []
        entries = full
    }

    /// The whole history, read from disk here if the background read hasn't finished yet: for
    /// what would be wrong with part of it (searching it for an agent, clearing, saving, importing).
    func loaded() -> BrowsingHistory {
        if !isLoaded { finishLoading(store.load()) }
        return entries
    }

    /// Records a visit and saves a moment later.
    func record(_ url: URL, title: String, at date: Date) {
        entries.record(url, title: title, at: date)
        if !isLoaded { visitsWhileLoading.append((url: url, title: title, date: date)) }
        scheduleSave()
    }

    /// Forgets every page, on disk too: the background read, if still running, is dropped.
    func clear() {
        isLoaded = true
        loadTask?.cancel()
        loadTask = nil
        visitsWhileLoading = []
        entries.clear()
        saveTask?.cancel()
        saveTask = nil
        if !isEphemeral { save() }
    }

    /// Forgets the pages last visited at or after `start` and returns them.
    func removeVisits(since start: Date) -> [HistoryEntry] {
        _ = loaded()
        let removed = entries.removeVisits(since: start)
        guard !removed.isEmpty, !isEphemeral else { return removed }
        saveTask?.cancel()
        saveTask = nil
        save()
        return removed
    }

    /// Writes a save that is still waiting, now: for quitting.
    func saveIfPending() {
        guard saveTask != nil else { return }
        saveTask?.cancel()
        saveTask = nil
        save()
    }

    /// Stops every read and save. Used before the profile's folder is deleted.
    func cancel() {
        saveTask?.cancel()
        saveTask = nil
        loadTask?.cancel()
    }

    /// Encodes the history here and writes it off the main thread.
    private func save() {
        if let data = try? store.encode(loaded()) { writer.write(data, to: store.url) }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            saveTask = nil
            save()
        }
    }
}
