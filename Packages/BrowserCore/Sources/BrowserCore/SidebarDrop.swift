import Foundation

/// What dropping links, text or files on the sidebar opens: one new tab each, like Arc.
public enum SidebarDrop {
    /// More than this at once is almost always a mistake, like a folder's worth of files.
    public static let maxTabs = 10

    public enum Item: Sendable, Equatable {
        case url(URL)
        case text(String)
    }

    /// What to open, each as typed in ⌘T: an address, a file, or text to search for.
    /// Blank text and repeats are skipped; addresses other than web pages and files are searched.
    public static func openable(_ items: [Item]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in items {
            let text: String
            switch item {
            case .url(let url):
                guard ["http", "https", "file"].contains(url.scheme?.lowercased() ?? "") else { continue }
                text = url.absoluteString
            case .text(let raw):
                // Text with line breaks is one search, not a tab per line.
                text = raw.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            }
            guard !text.isEmpty, seen.insert(text).inserted else { continue }
            result.append(text)
            if result.count == maxTabs { break }
        }
        return result
    }
}
