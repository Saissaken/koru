import Foundation

/// A keyword that searches one site from ⌘T: "yt cats" searches YouTube for "cats".
public struct SearchShortcut: Codable, Sendable, Hashable, Identifiable {
    /// What you type before the search, lowercased and without spaces, like "yt".
    public var keyword: String
    /// The site, as ⌘T shows it: "Search YouTube".
    public var name: String
    /// The search address, with `%s` where the search goes.
    public var template: String

    public var id: String { keyword }

    public init(keyword: String, name: String, template: String) {
        self.keyword = keyword
        self.name = name
        self.template = template
    }

    public static let placeholder = "%s"

    /// The address that searches for `query`. The query is encoded so "c++ & rust" stays itself.
    public func url(for query: String) -> URL? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: Self.queryAllowed) else { return nil }
        guard let url = URL(string: template.replacingOccurrences(of: Self.placeholder, with: encoded)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host?.isEmpty == false else { return nil }
        return url
    }

    /// Only unreserved characters stay as they are, so a query can't break the address around it.
    private static let queryAllowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    /// Shortcuts every Koru starts with. Keywords are short but not common words, so a plain
    /// search like "a dog" or "so what" never goes to a site by surprise.
    public static let builtIn: [SearchShortcut] = [
        .init(keyword: "yt", name: "YouTube", template: "https://www.youtube.com/results?search_query=%s"),
        .init(keyword: "gh", name: "GitHub", template: "https://github.com/search?q=%s"),
        .init(keyword: "wiki", name: "Wikipedia", template: "https://en.wikipedia.org/wiki/Special:Search?search=%s"),
        .init(keyword: "maps", name: "Google Maps", template: "https://www.google.com/maps/search/%s"),
        .init(keyword: "amazon", name: "Amazon", template: "https://www.amazon.com/s?k=%s"),
        .init(keyword: "reddit", name: "Reddit", template: "https://www.reddit.com/search/?q=%s"),
        .init(keyword: "imdb", name: "IMDb", template: "https://www.imdb.com/find/?q=%s"),
        .init(keyword: "ddg", name: "DuckDuckGo", template: "https://duckduckgo.com/?q=%s"),
        .init(keyword: "mdn", name: "MDN", template: "https://developer.mozilla.org/search?q=%s"),
        .init(keyword: "npm", name: "npm", template: "https://www.npmjs.com/search?q=%s"),
    ]

    /// A keyword as it's stored: trimmed and lowercased. Nil when it's empty or has a space.
    public static func normalizedKeyword(_ raw: String) -> String? {
        let keyword = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty, !keyword.contains(where: \.isWhitespace) else { return nil }
        return keyword
    }

    /// Why a shortcut can't be saved as typed.
    public enum Problem: Error, Equatable, Sendable {
        case keyword, name, template
    }

    /// A shortcut from what someone typed in Settings or passed to `searchShortcuts.add`.
    /// A template without `%s` gets the search added at its end, so "https://example.com/?q=" works.
    public static func make(keyword rawKeyword: String, name rawName: String, template rawTemplate: String) throws -> SearchShortcut {
        guard let keyword = normalizedKeyword(rawKeyword) else { throw Problem.keyword }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Problem.name }
        var template = rawTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        if !template.contains(placeholder) { template += placeholder }
        let shortcut = SearchShortcut(keyword: keyword, name: name, template: template)
        guard shortcut.url(for: "test") != nil else { throw Problem.template }
        return shortcut
    }
}

/// The shortcuts someone has: the built-in ones they kept, plus their own.
/// Stored as changes to the built-in list, so a shortcut added in a later Koru reaches everyone.
public struct SearchShortcutSettings: Codable, Sendable, Equatable {
    /// Shortcuts added in Settings, in the order they were added. One with a built-in's keyword replaces it.
    public var custom: [SearchShortcut] = []
    /// Keywords of built-in shortcuts that were removed.
    public var removedBuiltIns: [String] = []

    public init(custom: [SearchShortcut] = [], removedBuiltIns: [String] = []) {
        self.custom = custom
        self.removedBuiltIns = removedBuiltIns
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        custom = (try? c.decodeIfPresent([SearchShortcut].self, forKey: .custom)) ?? []
        removedBuiltIns = (try? c.decodeIfPresent([String].self, forKey: .removedBuiltIns)) ?? []
    }

    /// Every shortcut that works now: built-in ones first, in their order, then your own.
    public var all: [SearchShortcut] {
        let removed = Set(removedBuiltIns)
        let kept = SearchShortcut.builtIn.map { builtIn in
            custom.first { $0.keyword == builtIn.keyword } ?? builtIn
        }.filter { !removed.contains($0.keyword) }
        let builtInKeywords = Set(SearchShortcut.builtIn.map(\.keyword))
        return kept + custom.filter { !builtInKeywords.contains($0.keyword) }
    }

    public func shortcut(_ keyword: String) -> SearchShortcut? {
        guard let keyword = SearchShortcut.normalizedKeyword(keyword) else { return nil }
        return all.first { $0.keyword == keyword }
    }

    /// Adds a shortcut, or changes the one with the same keyword.
    public mutating func add(_ shortcut: SearchShortcut) {
        if let index = custom.firstIndex(where: { $0.keyword == shortcut.keyword }) {
            custom[index] = shortcut
        } else {
            custom.append(shortcut)
        }
        removedBuiltIns.removeAll { $0 == shortcut.keyword }
    }

    /// Removes the shortcut with this keyword. False when there's none.
    @discardableResult
    public mutating func remove(_ rawKeyword: String) -> Bool {
        guard let keyword = SearchShortcut.normalizedKeyword(rawKeyword), shortcut(keyword) != nil else { return false }
        custom.removeAll { $0.keyword == keyword }
        if SearchShortcut.builtIn.contains(where: { $0.keyword == keyword }), !removedBuiltIns.contains(keyword) {
            removedBuiltIns.append(keyword)
        }
        return true
    }

    /// "yt cats" → YouTube and "cats". Nil unless the text starts with a keyword, a space and a search.
    public func match(_ raw: String) -> (shortcut: SearchShortcut, query: String)? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let space = text.firstIndex(where: \.isWhitespace) else { return nil }
        let query = text[space...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let shortcut = shortcut(String(text[..<space])) else { return nil }
        return (shortcut, query)
    }

    /// Where typed text goes when it starts with a shortcut.
    public func url(for text: String) -> URL? {
        guard let (shortcut, query) = match(text) else { return nil }
        return shortcut.url(for: query)
    }
}
