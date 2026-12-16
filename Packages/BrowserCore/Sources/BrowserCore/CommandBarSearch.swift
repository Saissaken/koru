import Foundation

/// What the command bar offers for a piece of typed text.
public enum CommandSuggestion: Equatable, Sendable, Identifiable {
    case open(URL)
    case search(String)
    case switchToTab(Tab.ID, title: String, url: URL?)
    case command(CommandEntry)
    /// A page from history that isn't open in a tab.
    case history(URL, title: String)

    public var id: String {
        switch self {
        case .open(let url): "open:\(url.absoluteString)"
        case .search(let query): "search:\(query)"
        case .switchToTab(let id, _, _): "tab:\(id.uuidString)"
        case .command(let entry): "command:\(entry.id)"
        case .history(let url, _): "history:\(url.absoluteString)"
        }
    }
}

/// Ranks suggestions for the command bar. Pure, so it's tested on Linux.
public enum CommandBarSearch {
    public static let maxTabResults = 6
    public static let maxCommandResults = 4
    public static let maxHistoryResults = 4

    /// - Parameter excluding: the tab the bar was opened from, which you don't need to switch to.
    /// - Parameter commands: what the bar can run, from `CommandCatalog.entries`. Shown only when typed for.
    public static func suggestions(
        for raw: String, tabs: [Tab], excluding current: Tab.ID? = nil, commands: [CommandEntry] = [],
        history: BrowsingHistory = BrowsingHistory()
    ) -> [CommandSuggestion] {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = tabs.filter { $0.id != current }

        guard !text.isEmpty else {
            // Empty: recent tabs, most recently used first.
            return candidates
                .sorted { $0.lastActiveAt > $1.lastActiveAt }
                .prefix(maxTabResults)
                .map(switchTo)
        }

        var results: [CommandSuggestion] = []
        switch AddressInput.resolve(text) {
        case .url(let url): results.append(.open(url))
        case .search(let query): results.append(.search(query))
        case nil: break
        }

        let scored = candidates
            .compactMap { tab in score(tab, query: text).map { (tab: tab, score: $0) } }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.tab.lastActiveAt > $1.tab.lastActiveAt }
            .prefix(maxTabResults)
        let tabMatches = scored.map { (suggestion: switchTo($0.tab), score: $0.score) }

        let commandMatches = commands
            .compactMap { entry in score(entry, query: text).map { (suggestion: CommandSuggestion.command(entry), score: $0) } }
            .sorted { $0.score > $1.score }
            .prefix(maxCommandResults)

        // History, leaving out pages already open in a tab.
        let open = Set(tabs.compactMap(\.url))
        let historyMatches = history.search(text, limit: maxHistoryResults, excluding: open).map { entry in
            (suggestion: CommandSuggestion.history(entry.url, title: entry.title),
             score: score(title: entry.title, url: entry.url, query: text) ?? 0)
        }

        // Strong matches (the text starts a host, a title or a command) beat the generic open or search, like Arc.
        // Among them a tab wins a tie, then a command, then history.
        let strong = (Array(tabMatches.prefix(1)) + commandMatches + Array(historyMatches.prefix(1))).filter { $0.score >= 100 }
            .enumerated()
            .sorted { $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset }
            .map(\.element.suggestion)
        let rest = (tabMatches.map(\.suggestion) + commandMatches.map(\.suggestion) + historyMatches.map(\.suggestion))
            .filter { !strong.contains($0) }
        return strong + results + rest
    }

    /// Higher is better; nil means no match. Short text only matches the start of a word.
    static func score(_ entry: CommandEntry, query: String) -> Int? {
        let q = normalize(query)
        guard !q.isEmpty else { return nil }
        let title = normalize(entry.choiceTitle.map { "\(entry.descriptor.title) \($0)" } ?? entry.descriptor.title)
        let choice = normalize(entry.choiceTitle ?? "")
        let words = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        let keywords = entry.keywords.map(normalize)

        if title.hasPrefix(q) || (!choice.isEmpty && choice.hasPrefix(q)) { return 105 }
        if q.count >= 2, words.contains(where: { $0.hasPrefix(q) }) { return 85 }
        if q.count >= 2, keywords.contains(where: { $0.hasPrefix(q) }) { return 75 }
        if q.count >= 3, title.contains(q) { return 50 }
        return nil
    }

    /// Higher is better; nil means no match.
    static func score(_ tab: Tab, query: String) -> Int? {
        score(title: tab.displayTitle, url: tab.url, query: query)
    }

    /// How well a page (a tab or a history entry) matches typed text. Higher is better; nil means no match.
    static func score(title rawTitle: String, url: URL?, query: String) -> Int? {
        let q = normalize(query)
        guard !q.isEmpty else { return nil }
        let title = normalize(rawTitle)
        let host = normalize(url?.host ?? "").replacingOccurrences(of: "www.", with: "")
        let address = normalize(url?.absoluteString ?? "")

        if host.hasPrefix(q) { return 120 }
        if title.hasPrefix(q) { return 110 }
        if title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { return 90 }
        if host.contains(q) { return 70 }
        if title.contains(q) { return 60 }
        if address.contains(q) { return 40 }
        return nil
    }

    private static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func switchTo(_ tab: Tab) -> CommandSuggestion {
        .switchToTab(tab.id, title: tab.displayTitle, url: tab.url)
    }
}
