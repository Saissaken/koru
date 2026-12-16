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
