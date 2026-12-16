import BrowserCore
import Foundation

/// Release notes in the app: a short "What's new" after each update, nightly or stable.
extension BrowserModel {
    public static let maxWhatsNewLines = 5

    /// Called at launch. Shows the lines this build brings that weren't shown before.
    /// On a first launch nothing shows: everything counts as seen.
    /// Every build's version is its build number, whichever channel it reached you on.
    public func loadReleaseNotes(_ notes: ReleaseNotes, version: String, channel: String) {
        currentNotes = notes.current(version: version)
        // A local build has no section of its own: show the latest notes there is.
        if currentNotes.isEmpty, let latest = notes.sections.first(where: { !$0.items.isEmpty }) { currentNotes = latest.items }
        releaseURL = URL(string: "https://github.com/Saissaken/koru/releases/" + (channel == "dev" ? "" : "tag/v\(version)"))
        let seen = seenNotesStore.load().map(Set.init)
        whatsNew = Array(ReleaseNotes.whatsNew(current: currentNotes, seen: seen).prefix(Self.maxWhatsNewLines))
        // Every line this build knows counts as seen from now on, so an update only shows what it adds.
        let known = notes.sections.flatMap(\.items).map(\.text)
        try? seenNotesStore.save(Array((seen ?? []).union(known)).sorted())
    }

    /// ⌘T "What's New": shows this build's notes again. Agents only get the text.
    func showWhatsNew(onScreen: Bool = true) -> CommandResult {
        if onScreen { whatsNew = Array(currentNotes.prefix(Self.maxWhatsNewLines)) }
        let text = currentNotes.map { "- " + ($0.kind.map { "\($0.rawValue): " } ?? "") + $0.text }.joined(separator: "\n")
        return CommandResult(text.isEmpty ? "No release notes for this build." : text)
    }

    public func dismissWhatsNew() { whatsNew = [] }
}
