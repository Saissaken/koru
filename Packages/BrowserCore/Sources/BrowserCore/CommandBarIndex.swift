import Foundation

/// What the command bar searches, with its text folded (case and diacritics) once. Folding is the
/// expensive part of matching, so the app builds an index when the bar opens and each keystroke
/// only compares strings. Pure, so it's tested on Linux.
public struct CommandBarIndex: Sendable {
    /// What the index was built from, so a caller can tell when it's out of date.
    public let tabs: [Tab]
    public let excluding: Tab.ID?
    public let commands: [CommandEntry]
    public let history: BrowsingHistory

    /// Tabs you can switch to: every tab but the one the bar was opened from.
    let candidates: [Indexed<Tab>]
    let foldedCommands: [Indexed<CommandEntry>]
    /// History entries that aren't open in a tab, most recent first.
    let historyPages: [Indexed<HistoryEntry>]

    /// - Parameter excluding: the tab the bar was opened from, which you don't need to switch to.
    /// - Parameter commands: what the bar can run, from `CommandCatalog.entries`.
    public init(tabs: [Tab], excluding current: Tab.ID? = nil, commands: [CommandEntry] = [], history: BrowsingHistory = BrowsingHistory()) {
        self.init(tabs: tabs, excluding: current, history: history, commands: commands,
                  foldedCommands: commands.map { Indexed(item: $0, folded: FoldedText(command: $0)) })
    }

    private init(tabs: [Tab], excluding current: Tab.ID?, history: BrowsingHistory, commands: [CommandEntry], foldedCommands: [Indexed<CommandEntry>]) {
        self.tabs = tabs
        self.excluding = current
        self.commands = commands
        self.history = history
        self.foldedCommands = foldedCommands
        candidates = tabs.filter { $0.id != current }.map { Indexed(item: $0, folded: FoldedText(title: $0.displayTitle, url: $0.url)) }
        let open = Set(tabs.compactMap(\.url))
        historyPages = history.entries.filter { !open.contains($0.url) }.map { Indexed(item: $0, folded: FoldedText(title: $0.title, url: $0.url)) }
    }

    /// True when the index was built from these tabs and history. Cheap when nothing changed:
    /// arrays that share storage compare equal at once.
    public func isCurrent(tabs: [Tab], excluding current: Tab.ID?, history: BrowsingHistory) -> Bool {
        excluding == current && self.tabs == tabs && self.history == history
    }

    /// The index for other tabs or history, keeping the commands already folded.
    public func updating(tabs: [Tab], excluding current: Tab.ID?, history: BrowsingHistory) -> CommandBarIndex {
        CommandBarIndex(tabs: tabs, excluding: current, history: history, commands: commands, foldedCommands: foldedCommands)
    }
}

/// An item with its text folded for matching.
struct Indexed<Item: Sendable>: Sendable {
    let item: Item
    let folded: FoldedText
}

/// The folded text a page or a command is matched on.
struct FoldedText: Sendable {
    /// A page's title, or a command's title followed by its choice.
    let title: String
    /// The title split into words.
    let words: [Substring]
    /// A page's host without "www.".
    let host: String
    /// A page's whole address.
    let address: String
    /// A command's choice title, like a profile name.
    let choice: String
    let keywords: [String]

    init(title rawTitle: String, url: URL?) {
        let title = CommandBarSearch.normalize(rawTitle)
        self.title = title
        words = Self.words(of: title)
        host = CommandBarSearch.normalize(url?.host ?? "").replacingOccurrences(of: "www.", with: "")
        address = CommandBarSearch.normalize(url?.absoluteString ?? "")
        choice = ""
        keywords = []
    }

    init(command entry: CommandEntry) {
        let title = CommandBarSearch.normalize(entry.choiceTitle.map { "\(entry.descriptor.title) \($0)" } ?? entry.descriptor.title)
        self.title = title
        words = Self.words(of: title)
        host = ""
        address = ""
        choice = CommandBarSearch.normalize(entry.choiceTitle ?? "")
        keywords = entry.keywords.map(CommandBarSearch.normalize)
    }

    private static func words(of title: String) -> [Substring] {
        title.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
    }

    /// How well a page matches folded, non-empty text. Higher is better; nil means no match.
    func pageScore(_ q: String) -> Int? {
        if host.hasPrefix(q) { return 120 }
        if title.hasPrefix(q) { return 110 }
        if words.contains(where: { $0.hasPrefix(q) }) { return 90 }
        if host.contains(q) { return 70 }
        if title.contains(q) { return 60 }
        if address.contains(q) { return 40 }
        return nil
    }

    /// How well a command matches folded, non-empty text of `length` characters. Short text only
    /// matches the start of a word.
    func commandScore(_ q: String, length: Int) -> Int? {
        if title.hasPrefix(q) || (!choice.isEmpty && choice.hasPrefix(q)) { return 105 }
        if length >= 2, words.contains(where: { $0.hasPrefix(q) }) { return 85 }
        if length >= 2, keywords.contains(where: { $0.hasPrefix(q) }) { return 75 }
        if length >= 3, title.contains(q) { return 50 }
        return nil
    }
}
