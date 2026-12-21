import Foundation

/// Tabs as links to take elsewhere: Markdown to paste in notes (`tabs.copyAsMarkdown`) and
/// `.webloc` files in a Finder folder (`tabs.saveToFolder`), which open in the default browser.
public enum TabLinks {
    public struct Link: Equatable, Sendable {
        public var title: String
        public var url: URL

        public init(title: String, url: URL) {
            self.title = title
            self.url = url
        }
    }

    /// The tabs that have an address, as links with the title shown in the sidebar.
    public static func links(_ tabs: [Tab]) -> [Link] {
        tabs.compactMap { tab in tab.url.map { Link(title: tab.displayTitle, url: $0) } }
    }

    /// `[Title](address)` for one link; a "- " list for several, one per line.
    public static func markdown(_ links: [Link]) -> String {
        let lines = links.map { link in
            let title = link.title.isEmpty ? (link.url.host ?? link.url.absoluteString) : link.title
            return "[\(escapedTitle(title))](\(escapedAddress(link.url)))"
        }
        return lines.count == 1 ? lines[0] : lines.map { "- " + $0 }.joined(separator: "\n")
    }

    /// Brackets and backslashes in a title would end the link text early.
    static func escapedTitle(_ title: String) -> String {
        var escaped = ""
        for character in title.replacingOccurrences(of: "\n", with: " ") {
            if "\\[]".contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return escaped
    }

    /// Parentheses and spaces in an address would end the link early.
    static func escapedAddress(_ url: URL) -> String {
        url.absoluteString
            .replacingOccurrences(of: " ", with: "%20")
            .replacingOccurrences(of: "(", with: "%28")
            .replacingOccurrences(of: ")", with: "%29")
    }

    /// A `.webloc` file: the property list Finder and Safari write for a link.
    public static func webloc(_ url: URL) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: ["URL": url.absoluteString], format: .xml, options: 0)
    }

    /// Longer file names are cut, so they stay readable in Finder.
    static let maxNameLength = 80

    /// A `.webloc` file name for each link, from its title, unique within the folder: names in
    /// `taken` (already in the folder, compared without case, as macOS does) get " 2", " 3"…
    public static func fileNames(for links: [Link], taken: Set<String> = []) -> [String] {
        var used = Set(taken.map { $0.lowercased() })
        return links.map { link in
            let base = baseName(link)
            var name = base + ".webloc"
            var number = 2
            while used.contains(name.lowercased()) {
                name = "\(base) \(number).webloc"
                number += 1
            }
            used.insert(name.lowercased())
            return name
        }
    }

    /// The title without characters Finder can't show or that hide a file (a leading dot).
    static func baseName(_ link: Link) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let cleaned = String(String.UnicodeScalarView(link.title.unicodeScalars.map { forbidden.contains($0) ? " " : $0 }))
        var name = cleaned.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while name.hasPrefix(".") { name.removeFirst() }
        if name.count > maxNameLength { name = String(name.prefix(maxNameLength)).trimmingCharacters(in: .whitespaces) }
        if name.isEmpty { name = link.url.host ?? "Link" }
        return name
    }
}
