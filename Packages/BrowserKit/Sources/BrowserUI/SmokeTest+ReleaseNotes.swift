#if DEBUG
import AppKit
import BrowserCore
import Foundation

/// The release notes' look in the running app: confetti, the card and the full view.
extension SmokeTest {
    /// Confetti after an update, the redesigned card and the full view. With `-SmokeScreenshots YES`
    /// it saves pictures of each, which CI uploads so the look can be checked without a Mac.
    static func checkReleaseNotesLook(model: BrowserModel) async throws {
        let notes = ReleaseNotes(markdown: """
        ## Unreleased

        ## \(BrowserApplication.version)
        _2026-12-16_

        - New: Confetti the first time Koru opens after an update.
        - New: Release Notes: every build's notes in one place, from What's New or ⌘T.
        - Improved: What's New reads better: lines by kind, in full width, with the build and its date.
        - Fixed: The close button on What's New is easier to hit.

        ## 30
        _2026-12-15_

        - New: Drag tabs, favorites and profiles in the sidebar to reorder them.
        - Fixed: Clicking a favorite no longer shows its tab twice.
        """)
        let before = model.celebrations
        // As if the last launch was an older build: this one is an update.
        model.lastLaunchStore.save(["version": ""], with: .shared)
        model.seenNotesStore.save([], with: .shared)
        model.loadReleaseNotes(notes, version: BrowserApplication.version, channel: "nightly")
        try expect(model.celebrations == before + 1, "the first launch after an update throws confetti")
        try expect(model.whatsNew.count == 4, "the update's lines show in What's New")
        try expect(model.currentRelease?.date == "2026-12-16", "What's New knows the build's date")
        try await Task.sleep(for: .milliseconds(300))
        if ConfettiView.isAllowed {
            try expect(ConfettiView.bursts == 1, "the window plays the confetti")
        } else {
            try expect(ConfettiView.bursts == 0, "with Reduce Motion on, no confetti")
            // Play it anyway, only here, so the screenshot shows it.
            ConfettiView.playsWithReduceMotion = true
            model.celebrate()
            try await waitUntil("the window plays the confetti") { ConfettiView.bursts == 1 }
            ConfettiView.playsWithReduceMotion = false
        }
        try await Task.sleep(for: .milliseconds(900))
        screenshot("whats-new-confetti")
        try await Task.sleep(for: .milliseconds(3500))
        screenshot("whats-new-card")

        let text = try await model.run(CommandInvocation(.appReleaseNotes)).text
        try expect(model.isReleaseNotesShown && model.whatsNew.isEmpty, "⌘T Release Notes opens the full view in place of the card")
        try expect(text.contains("## 30 (2026-12-15)"), "Release Notes returns every build as text")
        try await Task.sleep(for: .milliseconds(600))
        screenshot("release-notes")
        model.isReleaseNotesShown = false
        model.loadReleaseNotes(BrowserApplication.bundledReleaseNotes, version: BrowserApplication.version, channel: "dev")
        model.dismissWhatsNew()
    }

    /// With `-SmokeScreenshots YES`, saves the browser window as a PNG in `SmokeScreenshots` in the
    /// app's temporary folder: the sandbox writes nowhere else. CI copies them out of the container.
    /// `screencapture` draws glass and confetti as they are on screen; without screen recording
    /// permission it falls back to the window's own drawing.
    private static func screenshot(_ name: String) {
        guard UserDefaults.standard.bool(forKey: "SmokeScreenshots"),
              let window = NSApp.windows.first(where: { $0.windowController is BrowserWindowController }) else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmokeScreenshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(name + ".png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", String(window.windowNumber), file.path]
        try? process.run()
        process.waitUntilExit()
        if FileManager.default.fileExists(atPath: file.path) {
            say("    screenshot \(file.lastPathComponent)")
            return
        }
        guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: file)
            say("    screenshot \(file.lastPathComponent) (window drawing)")
        }
    }

    /// Release notes ship in the app and show once per new line, never on a first launch.
    static func checkWhatsNew(model: BrowserModel) throws {
        let bundled = BrowserApplication.bundledReleaseNotes
        try expect(bundled.sections.first?.isUnreleased == true, "RELEASE_NOTES.md is in the app")
        try expect(model.whatsNew.isEmpty, "nothing shows on a first launch")
        _ = model.showWhatsNew()
        try expect(!model.whatsNew.isEmpty, "⌘T What's New shows this build's notes")
        model.dismissWhatsNew()

        let next = ReleaseNotes(markdown: "## Unreleased\n- New: Something brand new.\n" + bundled.sections.flatMap(\.items).map { "- \($0.kind?.rawValue ?? "New"): \($0.text)" }.joined(separator: "\n"))
        model.loadReleaseNotes(next, version: BrowserApplication.version, channel: "nightly")
        try expect(model.whatsNew.map(\.text) == ["Something brand new."], "after an update, only the new lines show")
        model.loadReleaseNotes(next, version: BrowserApplication.version, channel: "nightly")
        try expect(model.whatsNew.isEmpty, "the same build doesn't show them twice")
        try expect(model.celebrations == 0, "no confetti on a first launch or on a relaunch")
    }
}
#endif
