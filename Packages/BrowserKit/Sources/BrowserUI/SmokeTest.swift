#if DEBUG
import AppKit
import Foundation

/// Launch with `-SmokeTest YES` to drive the real app end to end and exit with 0 or 1.
/// CI uses it so every change is checked in a running browser, not only compiled.
@MainActor
enum SmokeTest {
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "SmokeTest") }

    static func storageDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SmokeTest-\(UUID().uuidString)", isDirectory: true)
    }

    static func run(model: BrowserModel) {
        Task { @MainActor in
            do {
                try await check(model: model)
                print("SMOKE OK")
                exit(0)
            } catch {
                print("SMOKE FAILED: \(error)")
                exit(1)
            }
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static func check(model: BrowserModel) async throws {
        try expect(model.tabs.tabs.count == 1, "starts with one blank tab")

        model.go(to: "example.com")
        try await waitUntil("example.com loads") { model.tabs.selected?.displayTitle == "Example Domain" }

        model.newTab()
        try expect(model.tabs.tabs.count == 2, "⌘T opens a second tab")
        model.go(to: "swift concurrency")
        try await waitUntil("search goes to Google") { model.tabs.selected?.url?.host?.contains("google") == true }

        model.settings.isSidebarVisible = false
        model.settings.sidebarPosition = .trailing
        model.settings.isSidebarVisible = true

        model.closeSelected()
        try expect(model.tabs.selected?.displayTitle == "Example Domain", "closing returns to the previous tab")
        model.reopenClosedTab()
        try expect(model.tabs.tabs.count == 2, "⌘⇧T reopens the tab")
    }

    private static func expect(_ condition: Bool, _ what: String) throws {
        print(condition ? "  ✓ \(what)" : "  ✗ \(what)")
        if !condition { throw Failure(description: what) }
    }

    private static func waitUntil(_ what: String, timeout: Duration = .seconds(30), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { try expect(false, what) }
            try await Task.sleep(for: .milliseconds(200))
        }
        try expect(true, what)
    }
}
#endif
