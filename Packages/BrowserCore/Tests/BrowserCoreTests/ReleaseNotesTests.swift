import Foundation
import Testing
@testable import BrowserCore

@Suite struct ReleaseNotesTests {
    let notes = ReleaseNotes(markdown: """
    # Release notes

    Intro text with - a dash.

    ## Unreleased

    - New: Split view.
    - Fixed: A crash when
      closing the last tab.

    ## 0.1.0

    - New: Agents.
    - Something without a kind.
    """)

    @Test func parsesSectionsAndKinds() {
        #expect(notes.sections.map(\.title) == ["Unreleased", "0.1.0"])
        #expect(notes.sections[0].isUnreleased)
        #expect(notes.sections[0].items == [
            .init(kind: .new, text: "Split view."),
            .init(kind: .fixed, text: "A crash when closing the last tab."),
        ])
        #expect(notes.sections[1].items[1] == .init(kind: nil, text: "Something without a kind."))
    }

    @Test func buildShowsItsOwnSectionThenUnreleased() {
        #expect(notes.current(version: "0.1.0").map(\.text) == ["Agents.", "Something without a kind.", "Split view.", "A crash when closing the last tab."])
        #expect(notes.current(version: "9.9.9").count == 2)
        let stamped = ReleaseNotes(markdown: "## Unreleased\n\n## 21\n\n- New: History.\n\n## 20\n\n- New: Split view.\n")
        #expect(stamped.current(version: "21").map(\.text) == ["History."])
    }

    @Test func showsOnlyUnseenAndNothingOnFirstLaunch() {
        let current = notes.current(version: "0.1.0")
        #expect(ReleaseNotes.whatsNew(current: current, seen: nil).isEmpty)
        let new = ReleaseNotes.whatsNew(current: current, seen: ["Agents.", "Something without a kind."])
        #expect(new.map(\.text) == ["Split view.", "A crash when closing the last tab."])
    }

    @Test func markdownForGitHub() {
        #expect(notes.markdown(for: "Unreleased") == "- **New**: Split view.\n- **Fixed**: A crash when closing the last tab.")
        #expect(notes.markdown(for: "nope").isEmpty)
    }

    /// The real file must parse, with an Unreleased section and kinds on every line.
    @Test func repositoryNotesAreWellFormed() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let notes = ReleaseNotes(markdown: try String(contentsOf: repo.appendingPathComponent("RELEASE_NOTES.md"), encoding: .utf8))
        #expect(notes.sections.first?.isUnreleased == true)
        let unkinded = notes.sections.flatMap(\.items).filter { $0.kind == nil }.map(\.text)
        #expect(unkinded.isEmpty, "Start these with New:, Improved: or Fixed: \(unkinded)")

        // Lines waiting in changes/, one file per pull request.
        let folder = repo.appendingPathComponent("changes")
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files where file.hasSuffix(".md") && file != "README.md" {
            let text = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            let items = ReleaseNotes(markdown: "## Unreleased\n" + text).sections.flatMap(\.items)
            #expect(!items.isEmpty, "changes/\(file) has no lines")
            #expect(items.allSatisfy { $0.kind != nil }, "changes/\(file): start lines with New:, Improved: or Fixed:")
        }
    }
}

@Suite struct ReleaseNotesLayoutTests {
    let notes = ReleaseNotes(markdown: """
    ## Unreleased

    - Fixed: Waiting.

    ## 32
    _2026-12-16_

    - Fixed: A crash.
    - New: Confetti.
    - Plain line.
    - Improved: What's New.
    - New: Release notes view.

    ## 31

    ## 30

    - New: Older.
    """)

    @Test func readsTheDateUnderAHeading() {
        #expect(notes.section("32")?.date == "2026-12-16")
        #expect(notes.section("30")?.date == nil)
        #expect(notes.section("32")?.items.count == 5)
    }

    @Test func dateLinesMustLookLikeDates() {
        #expect(ReleaseNotes.dateLine("_2026-12-16_") == "2026-12-16")
        #expect(ReleaseNotes.dateLine("_soon_") == nil)
        #expect(ReleaseNotes.dateLine("_2026-1-160_") == nil)
        #expect(ReleaseNotes.dateLine("2026-12-16") == nil)
    }

    @Test func groupsNewThenImprovedThenFixed() {
        let groups = notes.section("32")!.groups
        #expect(groups.map(\.kind) == [.new, .improved, .fixed, nil])
        #expect(groups[0].items.map(\.text) == ["Confetti.", "Release notes view."])
    }

    @Test func releasesSkipUnreleasedAndEmptyBuilds() {
        #expect(notes.releases.map(\.title) == ["32", "30"])
    }

    @Test func celebratesOnlyAnUpdate() {
        #expect(!UpdateCelebration.shouldCelebrate(lastLaunched: nil, current: "32"))
        #expect(!UpdateCelebration.shouldCelebrate(lastLaunched: "32", current: "32"))
        #expect(!UpdateCelebration.shouldCelebrate(lastLaunched: "33", current: "32"))
        #expect(UpdateCelebration.shouldCelebrate(lastLaunched: "31", current: "32"))
        #expect(UpdateCelebration.shouldCelebrate(lastLaunched: "9", current: "10"))
        #expect(UpdateCelebration.shouldCelebrate(lastLaunched: "0.1.0", current: "32"))
    }
}
