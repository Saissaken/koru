import BrowserCore
import Foundation
import Testing

@Suite struct AppResetTests {
    private let files = FileManager.default

    /// A Library folder with a file in each place Koru saves, and one of another app's.
    private func makeReset(ownsLibrary: Bool = true) throws -> AppReset {
        let library = files.temporaryDirectory.appendingPathComponent("AppReset-\(UUID().uuidString)", isDirectory: true)
        let reset = AppReset(library: library, bundleID: "app.koru", ownsLibrary: ownsLibrary)
        for folder in reset.folders { try write(folder.appendingPathComponent("Deep/.hidden/data")) }
        try write(reset.storage.appendingPathComponent("Settings.json"))
        try write(library.appendingPathComponent("Application Support/other.app/file"))
        return reset
    }

    private func write(_ url: URL) throws {
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("old".utf8).write(to: url)
    }

    private func names(in folder: URL) -> [String] {
        ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    @Test func nothingIsPendingUntilAskedOrOnceCancelled() throws {
        let reset = try makeReset()
        #expect(reset.pending == nil)
        let request = AppReset.Request(processID: 42, updateChannel: .nightly)
        try reset.request(request)
        #expect(reset.pending == request)
        reset.cancel()
        #expect(reset.pending == nil)
        #expect(files.fileExists(atPath: reset.storage.appendingPathComponent("Deep/.hidden/data").path), "cancelling deletes nothing")
    }

    @Test(arguments: [true, false]) func wipeLeavesOnlyFirstRunSettingsWithTheChannel(ownsLibrary: Bool) throws {
        let reset = try makeReset(ownsLibrary: ownsLibrary)
        try reset.request(.init(processID: nil, updateChannel: .nightly))
        #expect(reset.wipe(keeping: .nightly).isEmpty)
        #expect(names(in: reset.storage) == ["Settings.json"])
        for folder in reset.folders.dropFirst() { #expect(names(in: folder).isEmpty, "\(folder.lastPathComponent)") }
        var expected = BrowserSettings()
        expected.updateChannel = .nightly
        #expect(JSONFileStore<BrowserSettings>(url: reset.storage.appendingPathComponent("Settings.json")).load() == expected)
        #expect(!expected.hasCompletedOnboarding, "the welcome tour shows again")
        #expect(reset.pending == nil, "the next launch doesn't reset again")
        #expect(files.fileExists(atPath: reset.library.appendingPathComponent("Application Support/other.app/file").path))
    }

    @Test func outsideTheSandboxOnlyKorusOwnFoldersAreEmptied() throws {
        let reset = try makeReset(ownsLibrary: false)
        for folder in reset.folders { #expect(folder.lastPathComponent == "app.koru") }
    }

    @Test func aMarkerSurvivesAStorageFolderDeletedHalfway() throws {
        let reset = try makeReset()
        try reset.request(.init(processID: nil, updateChannel: .stable))
        try files.removeItem(at: reset.storage)
        #expect(reset.pending?.updateChannel == .stable)
        #expect(reset.wipe(keeping: .stable).isEmpty)
    }

    @Test func onlyAPersonCanResetKoru() throws {
        let descriptor = try #require(CommandCatalog.builtIn.first { $0.id == .appReset })
        #expect(descriptor.showsInCommandBar)
        #expect(!descriptor.availableToAgents)
        #expect(descriptor.isDestructive)
    }
}
