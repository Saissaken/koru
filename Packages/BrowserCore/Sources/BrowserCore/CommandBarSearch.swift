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
    /// A tab closed recently, brought back where it was (`tabs.reopen` with its id).
    case reopenTab(Tab.ID, title: String, url: URL?)
    /// A tab from the Archive, opened again (`tabs.restoreArchived` with its id).
    case restoreArchived(Tab.ID, title: String, url: URL?)
    /// Search one site with a keyword: "yt cats" searches YouTube for "cats".
    case searchSite(SearchShortcut, query: String)

    /// The page this line opens or shows, if it's a page.
    public var pageURL: URL? {
        switch self {
        case .open(let url), .history(let url, _), .related(let url, _, _): url
        case .switchToTab(_, _, let url), .reopenTab(_, _, let url), .restoreArchived(_, _, let url): url
        case .search, .command, .ask, .searchSite: nil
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
        case .reopenTab(let id, _, _): "closed:\(id.uuidString)"
        case .restoreArchived(let id, _, _): "archived:\(id.uuidString)"
        case .ask(let text): "ask:\(text)"
        case .searchSite(let shortcut, let query): "shortcut:\(shortcut.keyword):\(query)"
        }
    }
}

/// Ranks suggestions for the command bar. Pure, so it's tested on Linux.
public enum CommandBarSearch {
    public static let maxTabResults = 6
    public static let maxCommandResults = 4
    public static let maxHistoryResults = 4
    /// With nothing typed: the most visited pages that aren't open, one per site.
    public static let maxFrequentResults = 3
    /// Visits a page needs before an empty bar offers it.
    public static let minFrequentVisits = 2
    /// Recently closed tabs: the latest with nothing typed, the best matches while typing.
    public static let maxClosedResults = 3
    /// Archived tabs shown while typing: only the best matches.
    public static let maxArchivedResults = 3

    /// - Parameter excluding: the tab the bar was opened from, which you don't need to switch to.
    /// - Parameter commands: what the bar can run, from `CommandCatalog.entries`. Shown only when typed for.
    /// While the user types, build a `CommandBarIndex` once and call `suggestions(for:in:)` instead.
    public static func suggestions(
        for raw: String, tabs: [Tab], excluding current: Tab.ID? = nil, commands: [CommandEntry] = [],
        history: BrowsingHistory = BrowsingHistory(), closed: [Tab] = [], archived: [Tab] = [],
        shortcuts: SearchShortcutSettings = SearchShortcutSettings()
    ) -> [CommandSuggestion] {
        // Nothing typed lists recent tabs, recently closed ones and frequent pages: there's no text to fold.
        guard !isBlank(raw) else {
            let open = Set(tabs.compactMap(\.url))
            let reopen = latestClosed(closed, open: open)
            let recent = recentTabs(tabs.filter { $0.id != current }) + reopen
            guard !history.entries.isEmpty else { return recent }
            let shown = open.union(reopen.compactMap(\.pageURL))
            return recent + frequentPages(history.entries.lazy.filter { !shown.contains($0.url) })
        }
        let index = CommandBarIndex(tabs: tabs, excluding: current, commands: commands, history: history)
        return suggestions(for: raw, in: index, closed: closed, archived: archived, shortcuts: shortcuts)
    }

    /// The `tabs.recentlyClosed` list: every closed tab, latest first, or those matching the text.
    public static func closedTabs(matching raw: String, in closed: [Tab]) -> [CommandSuggestion] {
        let q = normalize(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return closed.map(reopen) }
        return matchingClosed(q, FuzzyQuery(q), in: closed, limit: closed.count, as: reopen).map(\.suggestion)
    }

    /// The Archive in ⌘T (`tabs.restoreArchived`): every archived tab, latest first, or those matching the text.
    public static func archivedTabs(matching raw: String, in archived: [Tab]) -> [CommandSuggestion] {
        let q = normalize(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return archived.map(restore) }
        return matchingClosed(q, FuzzyQuery(q), in: archived, limit: archived.count, as: restore).map(\.suggestion)
    }

    /// Suggestions from text folded once in `index`, so a keystroke only compares strings.
    /// - Parameter closed: tabs closed recently, latest first. Few, so they're folded per keystroke.
    /// - Parameter archived: the Archive, latest first. Found only while typing.
    /// - Parameter shortcuts: text that starts with one of their keywords searches that site first.
    public static func suggestions(
        for raw: String, in index: CommandBarIndex, closed: [Tab] = [], archived: [Tab] = [],
        shortcuts: SearchShortcutSettings = SearchShortcutSettings()
    ) -> [CommandSuggestion] {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let open = Set(index.tabs.compactMap(\.url))
        guard !text.isEmpty else {
            let reopen = latestClosed(closed, open: open)
            let shown = Set(reopen.compactMap(\.pageURL))
            return recentTabs(index.candidates.map(\.item)) + reopen
                + frequentPages(index.historyPages.lazy.map(\.item).filter { !shown.contains($0.url) })
        }

        var results: [CommandSuggestion] = []
        switch AddressInput.resolve(text) {
        case .url(let url): results.append(.open(url))
        case .search(let query): results.append(.search(query))
        case nil: break
        }

        let q = normalize(text)
        let fuzzy = FuzzyQuery(q)
        let tabScored = q.isEmpty ? [] : matchingTabs(q, fuzzy, in: index)
        let commandScored = q.isEmpty ? [] : matchingCommands(q, fuzzy, in: index)
        let closedScored = q.isEmpty ? [] : matchingClosed(q, fuzzy, in: notOpen(closed, open), limit: maxClosedResults, as: reopen)
        let closedPages = open.union(closed.compactMap(\.url))
        let archivedScored = q.isEmpty || archived.isEmpty
            ? [] : matchingClosed(q, fuzzy, in: notOpen(archived, closedPages), limit: maxArchivedResults, as: restore)
        // A page closed a moment ago shows once: as the tab to reopen, not again from history.
        let reopened = Set((closedScored + archivedScored).compactMap(\.suggestion.pageURL))
        let historyMatches = (q.isEmpty ? [] : matchingHistory(q, fuzzy, in: index))
            .filter { $0.suggestion.pageURL.map { !reopened.contains($0) } ?? true }

        // Strong matches (the text starts a host, a title or a command, or spells a command's initials) beat the generic open or search, like Arc.
        // Among them a tab wins a tie, then a closed tab, a command, then history (a stable sort keeps that order).
        var candidatesForTop: [Scored] = Array(tabScored.prefix(1))
        candidatesForTop += closedScored.prefix(1)
        candidatesForTop += archivedScored.prefix(1)
        candidatesForTop += commandScored
        candidatesForTop += historyMatches.prefix(1)
        let strongScored = candidatesForTop.filter { $0.score >= 100 }
        let strong: [CommandSuggestion] = stableSortedByScore(strongScored).map(\.suggestion)
        let all: [CommandSuggestion] = (tabScored + closedScored + archivedScored + commandScored + historyMatches).map(\.suggestion)
        let rest = all.filter { !strong.contains($0) }
        // A keyword was typed on purpose: its site's search comes before everything else.
        guard let (shortcut, query) = shortcuts.match(text) else { return strong + results + rest }
        return [.searchSite(shortcut, query: query)] + strong + results + rest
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

    /// The most visited of `pages` (at least `minFrequentVisits`), then the latest, one per site.
    /// One pass that keeps a few more than shown, to pick one per site from.
    private static func frequentPages<Pages: Sequence>(_ pages: Pages) -> [CommandSuggestion] where Pages.Element == HistoryEntry {
        let keep = maxFrequentResults * 4
        var top: [HistoryEntry] = []
        for page in pages where page.visitCount >= minFrequentVisits {
            if top.count == keep, let last = top.last, !visitedMore(page, than: last) { continue }
            top.insert(page, at: top.firstIndex { visitedMore(page, than: $0) } ?? top.endIndex)
            if top.count > keep { top.removeLast() }
        }
        var sites = Set<String>()
        return top.filter { sites.insert($0.url.host ?? $0.url.absoluteString).inserted }
            .prefix(maxFrequentResults)
            .map { CommandSuggestion.history($0.url, title: $0.title) }
    }

    /// The latest closed tabs whose page isn't open again.
    private static func latestClosed(_ closed: [Tab], open: Set<URL>) -> [CommandSuggestion] {
        notOpen(closed, open).prefix(maxClosedResults).map(reopen)
    }

    /// Closed tabs whose page isn't open again, once per page: the latest close of it.
    private static func notOpen(_ closed: [Tab], _ open: Set<URL>) -> [Tab] {
        var seen = open
        return closed.filter { $0.url.map { seen.insert($0).inserted } ?? true }
    }

    /// Best first; a tie keeps the latest closed first.
    private static func matchingClosed(
        _ q: String, _ fuzzy: FuzzyQuery, in closed: [Tab], limit: Int, as make: (Tab) -> CommandSuggestion
    ) -> [Scored] {
        let scored = closed.compactMap { tab in
            FoldedText(title: tab.displayTitle, url: tab.url).pageScore(q, fuzzy: fuzzy).map { Scored(suggestion: make(tab), score: $0) }
        }
        return Array(stableSortedByScore(scored).prefix(limit))
    }

    private static func reopen(_ tab: Tab) -> CommandSuggestion {
        .reopenTab(tab.id, title: tab.displayTitle, url: tab.url)
    }

    private static func restore(_ tab: Tab) -> CommandSuggestion {
        .restoreArchived(tab.id, title: tab.displayTitle, url: tab.url)
    }

    private static func visitedMore(_ a: HistoryEntry, than b: HistoryEntry) -> Bool {
        a.visitCount != b.visitCount ? a.visitCount > b.visitCount : a.lastVisitedAt > b.lastVisitedAt
    }

    private static func matchingTabs(_ q: String, _ fuzzy: FuzzyQuery, in index: CommandBarIndex) -> [Scored] {
        index.candidates
            .compactMap { page in page.folded.pageScore(q, fuzzy: fuzzy).map { (tab: page.item, score: $0) } }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.tab.lastActiveAt > $1.tab.lastActiveAt }
            .prefix(maxTabResults)
            .map { Scored(suggestion: switchTo($0.tab), score: $0.score) }
    }

    /// Best first; a tie keeps the catalog's order ("nt": New Tab before Next Tab).
    private static func matchingCommands(_ q: String, _ fuzzy: FuzzyQuery, in index: CommandBarIndex) -> [Scored] {
        let length = q.count
        let scored = index.foldedCommands
            .compactMap { command in
                command.folded.commandScore(q, length: length, fuzzy: fuzzy).map { Scored(suggestion: .command(command.item), score: $0) }
            }
        return Array(stableSortedByScore(scored).prefix(maxCommandResults))
    }

    /// History, leaving out pages already open in a tab, in the order of `BrowsingHistory.search`.
    private static func matchingHistory(_ q: String, _ fuzzy: FuzzyQuery, in index: CommandBarIndex) -> [Scored] {
        index.historyPages
            .compactMap { page in page.folded.pageScore(q, fuzzy: fuzzy).map { (entry: page.item, score: $0) } }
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
        return FoldedText(command: entry).commandScore(q, length: q.count, fuzzy: FuzzyQuery(q))
    }

    /// Higher is better; nil means no match.
    static func score(_ tab: Tab, query: String) -> Int? {
        score(title: tab.displayTitle, url: tab.url, query: query)
    }

    /// How well a page (a tab or a history entry) matches typed text. Higher is better; nil means no match.
    static func score(title rawTitle: String, url: URL?, query: String) -> Int? {
        let q = normalize(query)
        guard !q.isEmpty else { return nil }
        return FoldedText(title: rawTitle, url: url).pageScore(q, fuzzy: FuzzyQuery(q))
    }

    /// Case and diacritics don't matter: "economia" finds "Economía".
    static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func switchTo(_ tab: Tab) -> CommandSuggestion {
        .switchToTab(tab.id, title: tab.displayTitle, url: tab.url)
    }
}
