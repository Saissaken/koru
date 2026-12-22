import BrowserCore
import Foundation

/// Release notes in the app: a short "What's new" after each update, nightly or stable, a
/// confetti burst the first time an update opens, and every build's notes in one view.
extension BrowserModel {
    public static let maxWhatsNewLines = 5

    /// Called at launch. Shows the lines this build brings that weren't shown before.
    /// On a first launch nothing shows: everything counts as seen.
    /// Every build's version is its build number, whichever channel it reached you on.
    public func loadReleaseNotes(_ notes: ReleaseNotes, version: String, channel: String) {
        releaseNotes = notes
        self.version = version
        currentNotes = notes.current(version: version)
        // A local build has no section of its own: show the latest notes there is.
        if currentNotes.isEmpty, let latest = notes.releases.first { currentNotes = latest.items }
        releaseURL = URL(string: "https://github.com/Saissaken/koru/releases/" + (channel == "dev" ? "" : "tag/v\(version)"))
        let seen = seenNotesStore.load(with: .shared).map(Set.init)
        whatsNew = Array(ReleaseNotes.whatsNew(current: currentNotes, seen: seen).prefix(Self.maxWhatsNewLines))
        // Every line this build knows counts as seen from now on, so an update only shows what it adds.
        let known = notes.sections.flatMap(\.items).map(\.text)
        seenNotesStore.save(Array((seen ?? []).union(known)).sorted(), with: .shared)

        // A user who had Koru before but no record of the last version updated from a build
        // older than this feature: that's an update too.
        let lastLaunched = lastLaunchStore.load(with: .shared)?["version"] ?? (seen == nil ? nil : "")
        if UpdateCelebration.shouldCelebrate(lastLaunched: lastLaunched, current: version) { celebrate() }
        lastLaunchStore.save(["version": version], with: .shared)
    }

    /// Throws confetti over the window, unless Reduce Motion is on (the window checks).
    public func celebrate() { celebrations += 1 }

    /// The section heading What's New shows: "Koru 31", with its date when the notes have one.
    var currentRelease: ReleaseNotes.Section? {
        releaseNotes.section(version).flatMap { $0.items.isEmpty ? nil : $0 } ?? releaseNotes.releases.first
    }

    /// ⌘T "What's New": shows this build's notes again. Agents only get the text.
    func showWhatsNew(onScreen: Bool = true) -> CommandResult {
        if onScreen { whatsNew = Array(currentNotes.prefix(Self.maxWhatsNewLines)) }
        let text = currentNotes.map(Self.line).joined(separator: "\n")
        return CommandResult(text.isEmpty ? "No release notes for this build." : text)
    }

    /// ⌘T "Release Notes": every build's notes, newest first. Agents only get the text.
    func showReleaseNotes(onScreen: Bool = true) -> CommandResult {
        if onScreen { openReleaseNotes() }
        let text = releaseNotes.releases.map { section in
            "## \(section.title)" + (section.date.map { " (\($0))" } ?? "") + "\n" + section.items.map(Self.line).joined(separator: "\n")
        }.joined(separator: "\n\n")
        return CommandResult(text.isEmpty ? "No release notes in this build." : text)
    }

    /// The full view replaces the card: one place at a time tells you what's new.
    public func openReleaseNotes() {
        whatsNew = []
        isReleaseNotesShown = true
    }

    public func dismissWhatsNew() { whatsNew = [] }

    private static func line(_ item: ReleaseNotes.Item) -> String {
        "- " + (item.kind.map { "\($0.rawValue): " } ?? "") + item.text
    }
}
