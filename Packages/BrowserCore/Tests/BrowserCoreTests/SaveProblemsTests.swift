import Foundation
import Testing
@testable import BrowserCore

/// Saving through the background writer: reading back what's queued, and reporting failures.
@Suite struct SaveProblemsTests {
    final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [(SaveProblems.Kind, URL)] = []
        func add(_ kind: SaveProblems.Kind, _ url: URL) {
            lock.lock()
            items.append((kind, url))
            lock.unlock()
        }
        func kinds(for url: URL) -> [SaveProblems.Kind] {
            lock.lock()
            defer { lock.unlock() }
            return items.filter { $0.1 == url }.map(\.0)
        }
    }

    func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("problems-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func loadReadsWhatIsStillQueued() throws {
        let queue = DispatchQueue(label: "test")
        let writer = BackgroundFileWriter(queue: queue)
        let store = JSONFileStore<ImportOfferState>(url: tempDirectory().appendingPathComponent("ImportOffer.json"))
        queue.suspend()
        store.save(ImportOfferState(dismissed: true), with: writer)
        #expect(store.load() == nil)
        #expect(store.load(with: writer) == ImportOfferState(dismissed: true))
        queue.resume()
        writer.flush()
        #expect(store.load() == ImportOfferState(dismissed: true))
        #expect(store.load(with: writer) == ImportOfferState(dismissed: true))
    }

    @Test func leftoverFilesCarryTheirVersion() throws {
        let store = JSONFileStore<DownloadList>(url: tempDirectory().appendingPathComponent("Downloads.json"))
        try store.save(DownloadList())
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: store.url)) as? [String: Any])
        #expect(object["schemaVersion"] as? Int == 1)
        #expect(store.load() == DownloadList())
        #expect(JSONFileStore<PageWatchList>(url: store.url).schema?.version == 1)
        #expect(JSONFileStore<CrashReportLog>(url: store.url).schema?.version == 1)
    }

    @Test func failuresAreReported() throws {
        let seen = Seen()
        SaveProblems.shared.setHandler { kind, url, _ in seen.add(kind, url) }
        let directory = tempDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // A file stands where the folder should be, so the write can't happen.
        let blocker = directory.appendingPathComponent("blocker")
        try Data("x".utf8).write(to: blocker)
        let unwritable = blocker.appendingPathComponent("a.json")
        let writer = BackgroundFileWriter(label: "test")
        writer.write(Data("a".utf8), to: unwritable)
        writer.flush()
        #expect(seen.kinds(for: unwritable) == [.write])

        let unreadable = directory.appendingPathComponent("Downloads.json")
        try Data("not json".utf8).write(to: unreadable)
        #expect(JSONFileStore<DownloadList>(url: unreadable).load() == nil)
        #expect(seen.kinds(for: unreadable) == [.setAside])
    }

    @Test func contentsReadWhatIsStillQueued() throws {
        let queue = DispatchQueue(label: "test")
        let writer = BackgroundFileWriter(queue: queue)
        let url = tempDirectory().appendingPathComponent("Sites.json")
        #expect(writer.contents(of: url) == nil)
        queue.suspend()
        let sites = ["a.example"]
        writer.write(sites, encoder: JSONEncoder(), to: url)
        let queued = try #require(writer.contents(of: url))
        #expect(try JSONDecoder().decode([String].self, from: queued) == sites)
        writer.remove(url)
        #expect(writer.contents(of: url) == nil)
        queue.resume()
        writer.flush()
    }

    @Test func writeNowWritesAtOnce() throws {
        let url = tempDirectory().appendingPathComponent("sub/Counting.json")
        BackgroundFileWriter.writeNow(Data("x".utf8), to: url)
        #expect(try Data(contentsOf: url) == Data("x".utf8))
    }
}
