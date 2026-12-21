import Foundation

// A note on a tab: a few words to remember why it's open, under the row's name and on hover.
extension CommandID {
    public static let tabsSetNote: CommandID = "tabs.setNote"
}

extension CommandCatalog {
    static let tabNoteCommands: [CommandDescriptor] = [
        .init(.tabsSetNote, title: "Add a Note to Tab",
              summary: "Writes a note on a tab, shown under its name in the sidebar and when the pointer rests on it, and kept with the tab. Without a note, asks for one; an empty note removes it.",
              keywords: ["note", "comment", "memo", "remember", "why", "annotate", "label"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab."),
                          .init("note", required: false, summary: "The note. Empty: removes it.")],
              symbol: "note.text", availableToAgents: false),
    ]
}

public enum TabNote {
    /// Longer notes are cut: the row shows one line, the tooltip a few.
    public static let maxLength = 500

    /// A note as kept: trimmed, at most `maxLength` characters, nil when blank.
    public static func cleaned(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The note on one line, for the row under the tab's name.
    public static func oneLine(_ note: String) -> String {
        note.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
