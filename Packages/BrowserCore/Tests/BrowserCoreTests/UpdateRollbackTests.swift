import Foundation
import Testing
@testable import BrowserCore

@Suite struct UpdateRollbackTests {
    let kept = UpdateRollback.KeptVersion(build: "181", version: "181", keptAt: Date(timeIntervalSince1970: 0))

    @Test func goesBackOnlyToAnOlderBuild() {
        #expect(UpdateRollback.target(running: "182", kept: kept) == kept)
        #expect(UpdateRollback.target(running: "181", kept: kept) == nil)
        #expect(UpdateRollback.target(running: "180", kept: kept) == nil)
        #expect(UpdateRollback.target(running: "182", kept: nil) == nil)
    }

    @Test func comparesBuildsAsNumbers() {
        #expect(UpdateRollback.isOlder("9", than: "10"))
        #expect(UpdateRollback.isOlder("181", than: "181.1"))
        #expect(!UpdateRollback.isOlder("181.0", than: "181"))
        #expect(!UpdateRollback.isOlder("20", than: "3"))
    }

    @Test func skipsTheBuildYouLeft() {
        #expect(!UpdateRollback.offers("182", after: "182"))
        #expect(!UpdateRollback.offers("181", after: "182"))
        #expect(UpdateRollback.offers("183", after: "182"))
        #expect(UpdateRollback.offers("182", after: nil))
    }

    @Test func forgetsTheSkipOnceANewerBuildRuns() {
        #expect(UpdateRollback.stillSkipped("182", running: "181") == "182")
        #expect(UpdateRollback.stillSkipped("182", running: "182") == "182")
        #expect(UpdateRollback.stillSkipped("182", running: "183") == nil)
        #expect(UpdateRollback.stillSkipped(nil, running: "183") == nil)
    }

    @Test func copiesOncePerBuild() {
        #expect(UpdateRollback.needsCopy(running: "182", kept: kept))
        #expect(!UpdateRollback.needsCopy(running: "181", kept: kept))
        #expect(UpdateRollback.needsCopy(running: "181", kept: nil))
    }

    @Test func handsOverTheProcessToWaitForOnce() throws {
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storage) }
        #expect(UpdateRollback.takeHandover(in: storage) == nil)
        try UpdateRollback.handOver(from: 4242, in: storage)
        let first = UpdateRollback.takeHandover(in: storage)
        let second = UpdateRollback.takeHandover(in: storage)
        #expect(first == 4242)
        #expect(second == nil)
        try UpdateRollback.handOver(from: 0, in: storage)
        let none = UpdateRollback.takeHandover(in: storage)
        #expect(none == nil)
        try UpdateRollback.handOver(from: 4242, in: storage)
        UpdateRollback.cancelHandover(in: storage)
        let cancelled = UpdateRollback.takeHandover(in: storage)
        #expect(cancelled == nil)
    }

    @Test func keptVersionRoundTrips() throws {
        let data = try JSONEncoder().encode(kept)
        let decoded = try JSONDecoder().decode(UpdateRollback.KeptVersion.self, from: data)
        #expect(decoded == kept)
    }
}
