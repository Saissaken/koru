import Foundation

/// What the command bar offers for a piece of typed text.
public enum CommandSuggestion: Equatable, Sendable, Identifiable {
    case open(URL)
    case search(String)
    case switchToTab(Tab.ID, title: String, url: URL?)
    case command(CommandEntry)
    /// A page from history that isn't open in a tab.
    case history(URL, title: String)
    /// A page found by meaning (`SemanticRanking`), open in a tab or not.
    case related(URL, title: String, tab: Tab.ID?)

    /// The page this line opens or shows, if it's a page.
    public var pageURL: URL? {
        switch self {
        case .open(let url), .history(let url, _), .related(let url, _, _): url
        case .switchToTab(_, _, let url): url
        case .search, .command, .ask: nil
        }
    }
    /// Do what the sentence asks, with the on-device model (CommandIntent).
    case ask(String)

    public var id: String {
        switch self {
        case .open(let url): "open:\(url.absoluteString)"
        case .search(let query): "search:\(query)"
        case .switchToTab(let id, _, _): "tab:\(id.uuidString)"
        case .command(let entry): "command:\(entry.id)"
        case .history(let url, _): "history:\(url.absoluteString)"
        case .related(let url, _, _): "related:\(url.absoluteString)"
        case .ask(let text): "ask:\(text)"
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
    /// While the user types, build a `CommandBarIndex` once and call `suggestions(for:in:)` instead.
    public static func suggestions(
        for raw: String, tabs: [Tab], excluding current: Tab.ID? = nil, commands: [CommandEntry] = [],
        history: BrowsingHistory = BrowsingHistory()
    ) -> [CommandSuggestion] {
        // Nothing typed only lists recent tabs: there's no text to fold.
        guard !isBlank(raw) else { return recentTabs(tabs.filter { $0.id != current }) }
        return suggestions(for: raw, in: CommandBarIndex(tabs: tabs, excluding: current, commands: commands, history: history))
    }

    /// Suggestions from text folded once in `index`, so a keystroke only compares strings.
    public static func suggestions(for raw: String, in index: CommandBarIndex) -> [CommandSuggestion] {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return recentTabs(index.candidates.map(\.item)) }

        var results: [CommandSuggestion] = []
        switch AddressInput.resolve(text) {
        case .url(let url): results.append(.open(url))
        case .search(let query): results.append(.search(query))
        case nil: break
        }

        let q = normalize(text)
        let tabScored = q.isEmpty ? [] : matchingTabs(q, in: index)
        let commandScored = q.isEmpty ? [] : matchingCommands(q, in: index)
        let historyMatches = q.isEmpty ? [] : matchingHistory(q, in: index)

        // Strong matches (the text starts a host, a title or a command) beat the generic open or search, like Arc.
        // Among them a tab wins a tie, then a command, then history (a stable sort keeps that order).
        var candidatesForTop: [Scored] = Array(tabScored.prefix(1))
        candidatesForTop += commandScored
        candidatesForTop += historyMatches.prefix(1)
        let strongScored = candidatesForTop.filter { $0.score >= 100 }
        let strong: [CommandSuggestion] = stableSortedByScore(strongScored).map(\.suggestion)
        let all: [CommandSuggestion] = (tabScored + commandScored + historyMatches).map(\.suggestion)
        let rest = all.filter { !strong.contains($0) }
        return strong + results + rest
    }

    private static func isBlank(_ raw: String) -> Bool {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Most recently used first.
    private static func recentTabs(_ candidates: [Tab]) -> [CommandSuggestion] {
        candidates
            .sorted { $0.lastActiveAt > $1.lastActiveAt }
            .prefix(maxTabResults)
            .map(switchTo)
    }

    private static func matchingTabs(_ q: String, in index: CommandBarIndex) -> [Scored] {
        index.candidates
            .compactMap { page in page.folded.pageScore(q).map { (tab: page.item, score: $0) } }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.tab.lastActiveAt > $1.tab.lastActiveAt }
            .prefix(maxTabResults)
            .map { Scored(suggestion: switchTo($0.tab), score: $0.score) }
    }

    private static func matchingCommands(_ q: String, in index: CommandBarIndex) -> [Scored] {
        let length = q.count
        let scored = index.foldedCommands
            .compactMap { command in command.folded.commandScore(q, length: length).map { Scored(suggestion: .command(command.item), score: $0) } }
            .sorted { $0.score > $1.score }
        return Array(scored.prefix(maxCommandResults))
    }

    /// History, leaving out pages already open in a tab, in the order of `BrowsingHistory.search`.
    private static func matchingHistory(_ q: String, in index: CommandBarIndex) -> [Scored] {
        index.historyPages
            .compactMap { page in page.folded.pageScore(q).map { (entry: page.item, score: $0) } }
            .sorted { BrowsingHistory.ranks($0.entry, $0.score, before: $1.entry, $1.score) }
            .prefix(maxHistoryResults)
            .map { Scored(suggestion: .history($0.entry.url, title: $0.entry.title), score: $0.score) }
    }

    private struct Scored {
        var suggestion: CommandSuggestion
        var score: Int
    }

    private static func stableSortedByScore(_ items: [Scored]) -> [Scored] {
        let indexed: [(offset: Int, element: Scored)] = Array(items.enumerated())
        let sorted = indexed.sorted { a, b in
            a.element.score != b.element.score ? a.element.score > b.element.score : a.offset < b.offset
        }
        return sorted.map(\.element)
    }

    /// Higher is better; nil means no match. Short text only matches the start of a word.
    static func score(_ entry: CommandEntry, query: String) -> Int? {
        let q = normalize(query)
        guard !q.isEmpty else { return nil }
        return FoldedText(command: entry).commandScore(q, length: q.count)
    }

    /// Higher is better; nil means no match.
    static func score(_ tab: Tab, query: String) -> Int? {
        score(title: tab.displayTitle, url: tab.url, query: query)
    }

    /// How well a page (a tab or a history entry) matches typed text. Higher is better; nil means no match.
    static func score(title rawTitle: String, url: URL?, query: String) -> Int? {
        let q = normalize(query)
        guard !q.isEmpty else { return nil }
        return FoldedText(title: rawTitle, url: url).pageScore(q)
    }

    /// Case and diacritics don't matter: "economia" finds "Economía".
    static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func switchTo(_ tab: Tab) -> CommandSuggestion {
        .switchToTab(tab.id, title: tab.displayTitle, url: tab.url)
    }
}
