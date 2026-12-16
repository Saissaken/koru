import Foundation
import Testing
@testable import BrowserCore

@Suite struct BackgroundFileWriterTests {
    func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("writer-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func flushWritesEverythingQueued() throws {
        let writer = BackgroundFileWriter(label: "test")
        let directory = tempDirectory()
        let a = directory.appendingPathComponent("a.json"), b = directory.appendingPathComponent("sub/b.bin")
        writer.write(Data("a".utf8), to: a)
        writer.write(Data([1, 2]), to: b)
        writer.flush()
        #expect(try Data(contentsOf: a) == Data("a".utf8))
        #expect(try Data(contentsOf: b) == Data([1, 2]))
        #expect(writer.pendingChanges.isEmpty)
    }

    @Test func lastChangeToAFileWins() throws {
        let queue = DispatchQueue(label: "test")
        let writer = BackgroundFileWriter(queue: queue)
        let url = tempDirectory().appendingPathComponent("a.json")
        let other = tempDirectory().appendingPathComponent("b.json")
        queue.suspend()
        writer.write(Data("one".utf8), to: url)
        writer.write(Data("x".utf8), to: other)
        writer.write(Data("two".utf8), to: url)
        writer.write(Data("three".utf8), to: url)
        // One change a file, in the order each file was first queued.
        let pending = writer.pendingChanges
        #expect(pending.map { $0.url } == [url, other])
        #expect(pending.map { $0.change } == [.write(Data("three".utf8)), .write(Data("x".utf8))])
        queue.resume()
        writer.flush()
        #expect(try Data(contentsOf: url) == Data("three".utf8))
        #expect(try Data(contentsOf: other) == Data("x".utf8))
    }

    @Test func removalAfterWritesRunsInOrder() throws {
        let writer = BackgroundFileWriter(label: "test")
        let directory = tempDirectory()
        let file = directory.appendingPathComponent("old.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: file)
        writer.write(Data("new".utf8), to: directory.appendingPathComponent("new.bin"))
        writer.remove(file)
        writer.flush()
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("new.bin").path))
        // Removing a file that isn't there is fine.
        writer.remove(file)
        writer.flush()
    }

    @Test func writesFinishWithoutFlush() async throws {
        let writer = BackgroundFileWriter(label: "test")
        let url = tempDirectory().appendingPathComponent("a.json")
        writer.write(Data("a".utf8), to: url)
        for _ in 0..<200 where !FileManager.default.fileExists(atPath: url.path) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(try Data(contentsOf: url) == Data("a".utf8))
    }

    @Test func discardDropsOnlyThatFolder() {
        let queue = DispatchQueue(label: "test")
        let writer = BackgroundFileWriter(queue: queue)
        let root = tempDirectory()
        let deleted = root.appendingPathComponent("Profiles/A", isDirectory: true)
        let kept = root.appendingPathComponent("Profiles/AB/Session.json")
        queue.suspend()
        writer.write(Data("x".utf8), to: deleted.appendingPathComponent("Session.json"))
        writer.write(Data("y".utf8), to: kept)
        writer.dropPending(under: deleted)
        #expect(writer.pendingChanges.map { $0.url } == [kept])
        queue.resume()
        writer.discard(under: deleted)
        writer.flush()
        #expect(!FileManager.default.fileExists(atPath: deleted.path))
        #expect(FileManager.default.fileExists(atPath: kept.path))
    }
}
