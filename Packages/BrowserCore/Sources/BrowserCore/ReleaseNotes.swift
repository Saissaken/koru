import Foundation

/// RELEASE_NOTES.md, parsed. One source for the app's "What's new", GitHub releases and the website.
public struct ReleaseNotes: Equatable, Sendable {
    public struct Item: Hashable, Sendable {
        public enum Kind: String, Sendable, CaseIterable {
            case new = "New", improved = "Improved", fixed = "Fixed"
        }
        public var kind: Kind?
        public var text: String
    }

    public struct Section: Equatable, Sendable {
        /// "Unreleased" or a version like "0.1.0".
        public var title: String
        public var items: [Item]
        public var isUnreleased: Bool { title.caseInsensitiveCompare("Unreleased") == .orderedSame }
    }

    public var sections: [Section]

    /// Reads `## Title` headings and `- Kind: text` lines; everything else is ignored.
    public init(markdown: String) {
        var sections: [Section] = []
        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("## ") {
                sections.append(Section(title: String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces), items: []))
            } else if line.hasPrefix("- "), !sections.isEmpty {
                var text = String(line.dropFirst(2))
                var kind: Item.Kind?
                for k in Item.Kind.allCases where text.hasPrefix(k.rawValue + ":") {
                    kind = k
                    text = String(text.dropFirst(k.rawValue.count + 1)).trimmingCharacters(in: .whitespaces)
                }
                sections[sections.count - 1].items.append(Item(kind: kind, text: text))
            } else if !line.isEmpty, !line.hasPrefix("#"), let last = sections.indices.last, !sections[last].items.isEmpty,
                      raw.hasPrefix("  ") {
                // A wrapped bullet.
                sections[last].items[sections[last].items.count - 1].text += " " + line
            }
        }
        self.sections = sections
    }

    public func section(_ title: String) -> Section? { sections.first { $0.title == title } }

    /// What this build brings: its own section (the release moves the lines it ships under the
    /// build number), then anything still under Unreleased, as in a local build.
    public func current(version: String) -> [Item] {
        var items: [Item] = []
        if let own = section(version) { items += own.items }
        if let unreleased = sections.first(where: \.isUnreleased) { items += unreleased.items }
        return items
    }

    /// The lines to show after an update: what's current and not seen before. Nothing on first launch.
    public static func whatsNew(current: [Item], seen: Set<String>?) -> [Item] {
        guard let seen else { return [] }
        return current.filter { !seen.contains($0.text) }
    }

    /// One section as Markdown, for a GitHub release body.
    public func markdown(for title: String) -> String {
        guard let section = section(title) else { return "" }
        return section.items.map { item in
            "- " + (item.kind.map { "**\($0.rawValue)**: " } ?? "") + item.text
        }.joined(separator: "\n")
    }
}
