import BrowserCore
import Foundation
import WebEngine

/// One profile's search by meaning: reads pages as they finish loading, gives each a
/// fingerprint in the background (only while plugged in, or idle on battery), and answers ⌘T.
@MainActor
final class SemanticIndexer {
    /// Whether search by meaning is on. Set by the model from Settings.
    var isEnabled: () -> Bool = { false }
    /// The profile's history, to backfill pages by title and drop the ones it forgot.
    var history: () -> BrowsingHistory = { BrowsingHistory() }
    /// The profile's open tabs: indexed and kept even when history doesn't have them.
    var openTabs: () -> [Tab] = { [] }

    private(set) var index = SemanticIndex()
    private var queue = SemanticQueue()
    /// Tab and history pages already embedded by title or found unreadable this launch.
    private var tried = Set<URL>()
    private var backfill: [PendingPage] = []
    private let store: SemanticIndexStore
    private var loading: Task<Void, Never>?
    private var isLoaded = false
    private var worker: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var isDirty = false

    /// Pages embedded between two checks of the power and idle state.
    static let batch = 8
    static let pause: Duration = .milliseconds(40)
    static let waitWhenBusy: Duration = .seconds(60)

    /// A private window's session: it never reads, keeps or searches pages.
    let isPrivate: Bool

    init(directory: URL, isPrivate: Bool = false) {
        self.isPrivate = isPrivate
        store = SemanticIndexStore(url: directory.appendingPathComponent("SemanticIndex.bin"))
    }

    var pendingCount: Int { queue.count }

    // MARK: Reading pages

    /// Called when a page finished loading: reads its text in the background and queues it.
    func pageLoaded(_ page: PageController) {
        guard !isPrivate, isEnabled(), let url = page.state.url, SemanticText.isIndexable(url) else { return }
        Task { [weak self] in
            guard let content = await page.indexableContent(), let self, isEnabled() else { return }
            let title = page.state.url == url ? page.state.title : ""
            let text = SemanticText.compose(title: title, description: content.description, body: content.text)
            guard !text.isEmpty else { return }
            queue.add(PendingPage(url: url, title: title, text: text))
            start()
        }
    }

    // MARK: Asking

    /// Pages close in meaning to the text, best first, and how many pages were searched.
    func search(_ text: String, limit: Int = 10) async -> (hits: [SemanticHit], searched: Int) {
        guard !isPrivate, isEnabled(), SemanticRanking.wantsMeaning(text) else { return ([], 0) }
        await load()
        guard !index.isEmpty, let query = await SemanticEngine.shared.embed(text), query.modelID == index.modelID else { return ([], 0) }
        let snapshot = index
        let hits = await Task.detached(priority: .userInitiated) { snapshot.search(query.vector, text: text, limit: limit) }.value
        return (hits, snapshot.count)
    }

    // MARK: Background work

    /// Starts the background work if there's anything to do and it isn't running.
    func start() {
        guard !isPrivate, worker == nil, isEnabled() else { return }
        worker = Task(priority: .utility) { [weak self] in
            await self?.work()
            self?.worker = nil
        }
    }

    private func work() async {
        await load()
        while !Task.isCancelled, isEnabled() {
            guard IndexingPolicy.mayIndex(SystemConditions.current()) else {
                try? await Task.sleep(for: Self.waitWhenBusy)
                continue
            }
            for _ in 0..<Self.batch {
                guard let page = nextPage() else { return }
                await embed(page)
                try? await Task.sleep(for: Self.pause)
            }
        }
    }

    private func nextPage() -> PendingPage? {
        if let page = queue.next() { return page }
        if backfill.isEmpty {
            backfill = SemanticQueue.backfill(from: history(), openTabs: openTabs(), index: index, skipping: tried, limit: 50)
        }
        return backfill.isEmpty ? nil : backfill.removeFirst()
    }

    private func embed(_ page: PendingPage) async {
        tried.insert(page.url)
        let text = page.text.isEmpty ? SemanticText.compose(title: page.title) : page.text
        let hash = SemanticText.hash(text)
        let model = await SemanticEngine.shared.modelID
        let sameModel = model != nil && model == index.modelID
        // A title-only fingerprint never replaces one made from the page's text.
        if sameModel, index.contains(page.url), page.text.isEmpty || !index.needsEmbedding(page.url, contentHash: hash) {
            index.updateTitle(page.url, to: page.title)
            return
        }
        guard let result = await SemanticEngine.shared.embed(text) else { return }
        index.adopt(modelID: result.modelID, dimension: result.vector.count)
        index.upsert(page.url, title: page.title, vector: result.vector, contentHash: hash, text: text)
        scheduleSave()
    }

    // MARK: Storage

    private func load() async {
        if isLoaded { return }
        if let loading { return await loading.value }
        let store = store
        let task = Task { [weak self] in
            let loaded = await Task.detached(priority: .utility) { store.load() }.value
            guard let self, !isLoaded else { return }
            if let loaded, index.isEmpty { index = loaded }
            isLoaded = true
            if forgetPagesHistoryForgot() { scheduleSave() }
        }
        loading = task
        await task.value
        loading = nil
    }

    /// Drops fingerprints of pages no longer in history nor open in a tab. True if any went.
    @discardableResult
    private func forgetPagesHistoryForgot() -> Bool {
        let known = SemanticQueue.keptPages(history: history(), openTabs: openTabs())
        let before = index.count
        index.retain { known.contains($0) }
        return index.count != before
    }

    /// Part of the history was cleared: drops those pages now, if the index is loaded (loading drops them anyway).
    func forgetPagesNoLongerInHistory() {
        guard isLoaded, forgetPagesHistoryForgot() else { return }
        scheduleSave()
    }

    /// Forgets everything: history was cleared, or search by meaning was turned off.
    func clear() {
        worker?.cancel()
        worker = nil
        queue.removeAll()
        backfill.removeAll()
        tried.removeAll()
        index.clear()
        isLoaded = true
        saveTask?.cancel()
        isDirty = false
        BackgroundFileWriter.shared.remove(store.url)
    }

    private func scheduleSave() {
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            forgetPagesHistoryForgot()
            let snapshot = index
            let store = store
            isDirty = false
            // Encoding a large index takes a moment: do it off the main thread too.
            await Task.detached(priority: .utility) { store.save(snapshot, with: .shared) }.value
        }
    }

    /// Queues pending changes now, at quit; `BrowserModel.saveNow()` then flushes them.
    func saveNow() {
        guard isDirty else { return }
        saveTask?.cancel()
        isDirty = false
        store.save(index, with: .shared)
    }
}

/// What `search.meaningStatus` answers.
struct SemanticStatus: Encodable {
    var enabled: Bool
    var model: String?
    var indexedPages: Int
    var waitingPages: Int
    /// Why indexing waits right now; nil when it may run.
    var waitingFor: String?
}
