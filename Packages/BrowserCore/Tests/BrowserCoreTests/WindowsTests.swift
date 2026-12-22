import Foundation
import Testing
@testable import BrowserCore

@Suite struct WindowsTests {
    let work = UUID(), home = UUID(), side = UUID()

    @Test func newWindowTakesTheFirstProfileWithoutOne() {
        #expect(WindowProfiles.forNewWindow(order: [work, home, side], shown: [work]) == home)
        #expect(WindowProfiles.forNewWindow(order: [work, home, side], shown: [home, work]) == side)
        #expect(WindowProfiles.forNewWindow(order: [work, home], shown: [home, work]) == nil)
    }

    @Test func aTabMovesToTheNextWindowOrTheOneNamed() {
        #expect(WindowProfiles.target(requested: nil, front: 0, count: 2) == 1)
        #expect(WindowProfiles.target(requested: nil, front: 2, count: 3) == 0)
        #expect(WindowProfiles.target(requested: 1, front: 2, count: 3) == 0)
        #expect(WindowProfiles.target(requested: 3, front: 2, count: 3) == nil)
        #expect(WindowProfiles.target(requested: 4, front: 0, count: 3) == nil)
        #expect(WindowProfiles.target(requested: nil, front: 0, count: 1) == nil)
    }

    @Test func restoresEachOtherProfileOnce() {
        let saved = SavedWindows(windows: [
            .init(profileID: work, frame: "{{0, 0}, {800, 600}}"),
            .init(profileID: home),
            .init(profileID: home, frame: "{{10, 10}, {800, 600}}"),
            .init(profileID: UUID()),
            .init(profileID: side),
        ])
        let restored = saved.toRestore(existing: [work, home, side], active: work)
        #expect(restored.map(\.profileID) == [home, side])
        #expect(restored.first?.frame == nil)
    }

    @Test func savesWithItsSchemaVersion() throws {
        let saved = SavedWindows(windows: [.init(profileID: work, frame: "{{0, 0}, {1, 1}}")])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Windows-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = JSONFileStore<SavedWindows>(url: url)
        try store.save(saved)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("schemaVersion"))
        #expect(store.load() == saved)
    }

    @Test func newWindowIsACommandWithKeys() {
        #expect(CommandCatalog.builtIn.contains { $0.id == .windowNew })
        #expect(Shortcuts().invocation(for: KeyChord(parsing: "cmd+n")!)?.id == .windowNew)
    }
}
