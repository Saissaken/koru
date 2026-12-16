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
        /// When the build shipped, as `yyyy-MM-dd`, from a `_2026-12-16_` line under the heading.
        public var date: String?
        public var isUnreleased: Bool { title.caseInsensitiveCompare("Unreleased") == .orderedSame }

        public init(title: String, items: [Item], date: String? = nil) {
            self.title = title
            self.items = items
            self.date = date
        }

        /// The items by kind, in the order people read them: New, Improved, Fixed, then the rest.
        /// Each group keeps the order its lines were written in.
        public var groups: [(kind: Item.Kind?, items: [Item])] { ReleaseNotes.grouped(items) }
    }

    /// Items by kind: New, Improved, Fixed, then lines without a kind. Empty groups are left out.
    public static func grouped(_ items: [Item]) -> [(kind: Item.Kind?, items: [Item])] {
        let order: [Item.Kind?] = Item.Kind.allCases.map { Optional($0) } + [nil]
        return order.compactMap { kind in
            let matching = items.filter { $0.kind == kind }
            return matching.isEmpty ? nil : (kind, matching)
        }
    }

    /// Builds that shipped something, newest first, as the file lists them. Unreleased is left out.
    public var releases: [Section] { sections.filter { !$0.isUnreleased && !$0.items.isEmpty } }

    public var sections: [Section]

    /// Reads `## Title` headings and `- Kind: text` lines; everything else is ignored.
    public init(markdown: String) {
        var sections: [Section] = []
        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("## ") {
                sections.append(Section(title: String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces), items: []))
            } else if let date = Self.dateLine(line), let last = sections.indices.last, sections[last].items.isEmpty {
                sections[last].date = date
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

    /// `_2026-12-16_` → `2026-12-16`.
    static func dateLine(_ line: String) -> String? {
        guard line.count == 12, line.hasPrefix("_"), line.hasSuffix("_") else { return nil }
        let date = line.dropFirst().dropLast()
        let parts = date.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [4, 2, 2], parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }) else { return nil }
        return String(date)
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
