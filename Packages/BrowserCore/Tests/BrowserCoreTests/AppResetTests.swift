import Foundation
import Testing
@testable import BrowserCore

struct AppResetTests {
    private func makeStorage() throws -> URL {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let storage = base.appendingPathComponent("app.koru", isDirectory: true)
        try FileManager.default.createDirectory(at: storage.appendingPathComponent("Profiles/one"), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: storage.appendingPathComponent("Settings.json"))
        try Data("{}".utf8).write(to: storage.appendingPathComponent("Profiles/one/Tabs.json"))
        return storage
    }

    @Test func nothingIsPendingUntilAsked() throws {
        let reset = AppReset(storage: try makeStorage())
        #expect(reset.pending == nil)
        try reset.request(processID: 42)
        #expect(reset.pending?.processID == 42)
    }

    @Test func theMarkerLivesOutsideTheStorageFolder() throws {
        let storage = try makeStorage()
        let reset = AppReset(storage: storage)
        #expect(reset.markerURL.deletingLastPathComponent().standardizedFileURL == storage.deletingLastPathComponent().standardizedFileURL)
        #expect(!reset.markerURL.path.hasPrefix(storage.path + "/"))
    }

    @Test func wipeDeletesEverythingAndTheMarker() throws {
        let storage = try makeStorage()
        let caches = storage.deletingLastPathComponent().appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        let reset = AppReset(storage: storage)
        try reset.request(processID: 42)
        try reset.wipe(alsoDeleting: [caches])
        #expect(!FileManager.default.fileExists(atPath: storage.path))
        #expect(!FileManager.default.fileExists(atPath: caches.path))
        #expect(reset.pending == nil)
    }

    @Test func wipeIsFineWhenThereIsNothingToDelete() throws {
        let storage = try makeStorage()
        try FileManager.default.removeItem(at: storage)
        let reset = AppReset(storage: storage)
        try reset.request(processID: 7)
        try reset.wipe(alsoDeleting: [storage.appendingPathComponent("missing")])
        #expect(reset.pending == nil)
    }

    @Test func cancelForgetsTheRequest() throws {
        let reset = AppReset(storage: try makeStorage())
        try reset.request(processID: 42)
        reset.cancel()
        #expect(reset.pending == nil)
        #expect(FileManager.default.fileExists(atPath: reset.storage.path))
    }

    @Test func theCommandIsDeclaredForPeopleOnly() throws {
        let descriptor = try #require(CommandCatalog.builtIn.first { $0.id == .appReset })
        #expect(descriptor.showsInCommandBar)
        #expect(!descriptor.availableToAgents)
        #expect(descriptor.arguments.isEmpty)
    }
}
