import Foundation

/// What gets embedded for a page, and the script that reads it.
public enum SemanticText {
    /// Long enough for the model's window (a few hundred tokens), short enough to keep the title's weight.
    public static let maxCharacters = 1500

    /// Title first, then the page's description, then the start of its main text, in one line.
    public static func compose(title: String, description: String = "", body: String = "") -> String {
        var parts: [String] = []
        for part in [title, description, body] {
            let clean = collapse(part)
            if !clean.isEmpty, !parts.contains(clean) { parts.append(clean) }
        }
        let text = parts.joined(separator: ". ")
        guard text.count > maxCharacters else { return text }
        let cut = text.prefix(maxCharacters)
        // End on a word, not half of one.
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > maxCharacters / 2 {
            return String(cut[..<space])
        }
        return String(cut)
    }

    /// One space between words; no line breaks, tabs or runs of spaces.
    public static func collapse(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    /// FNV-1a over the text's UTF-8: the same text gives the same number on every launch
    /// (Swift's `Hasher` changes per process).
    public static func hash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash
    }

    /// Only web pages are indexed.
    public static func isIndexable(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// Runs in its own script world after a page loads (the body of an async function). Answers
    /// the page's description and the start of its main text, or nothing on a page with a
    /// password field: sign-in pages and what's typed near them are never read.
    public static let captureScript = """
    if (!document.body || document.querySelector('input[type="password"]')) return null;
    const meta = document.querySelector('meta[name="description"], meta[property="og:description"]');
    const root = document.querySelector('main, article, [role="main"]') || document.body;
    return { description: meta ? String(meta.content || '') : '', text: String(root.innerText || '').slice(0, 4000) };
    """
}

/// When the background indexer may work, so it never costs battery or a hot Mac.
public struct IndexingConditions: Equatable, Sendable {
    public enum Thermal: Int, Sendable, Comparable {
        case nominal, fair, serious, critical
        public static func < (a: Thermal, b: Thermal) -> Bool { a.rawValue < b.rawValue }
    }

    public var isOnACPower: Bool
    /// Seconds since the last keyboard, mouse or trackpad event.
    public var idleSeconds: Double
    public var isLowPowerMode: Bool
    public var thermal: Thermal

    public init(isOnACPower: Bool, idleSeconds: Double, isLowPowerMode: Bool = false, thermal: Thermal = .nominal) {
        self.isOnACPower = isOnACPower
        self.idleSeconds = idleSeconds
        self.isLowPowerMode = isLowPowerMode
        self.thermal = thermal
    }
}

public enum IndexingPolicy {
    /// On battery, the indexer waits until nobody has touched the Mac for this long.
    public static let idleSeconds: Double = 60

    /// Plugged in, or idle on battery without Low Power Mode; never while the Mac runs hot.
    public static func mayIndex(_ c: IndexingConditions) -> Bool {
        guard c.thermal < .serious else { return false }
        if c.isOnACPower { return true }
        return !c.isLowPowerMode && c.idleSeconds >= idleSeconds
    }

    /// Why the indexer is waiting, for `search.meaningStatus`. Nil when it may work.
    public static func reasonToWait(_ c: IndexingConditions) -> String? {
        if c.thermal >= .serious { return "The Mac is hot." }
        if c.isOnACPower { return nil }
        if c.isLowPowerMode { return "Low Power Mode is on." }
        if c.idleSeconds < idleSeconds { return "On battery: waiting until the Mac is idle." }
        return nil
    }
}

/// A page waiting for its fingerprint.
public struct PendingPage: Equatable, Sendable {
    public var url: URL
    public var title: String
    public var text: String

    public init(url: URL, title: String, text: String) {
        self.url = url
        self.title = title
        self.text = text
    }
}

/// Pages loaded since the indexer last ran, oldest first. A page loaded again replaces its old
/// place; past the cap, the oldest are dropped (they're backfilled from history by title later).
public struct SemanticQueue: Equatable, Sendable {
    public static let capacity = 200
    public private(set) var pages: [PendingPage] = []

    public init() {}

    public var count: Int { pages.count }
    public var isEmpty: Bool { pages.isEmpty }

    public mutating func add(_ page: PendingPage) {
        guard SemanticText.isIndexable(page.url) else { return }
        pages.removeAll { $0.url == page.url }
        pages.append(page)
        if pages.count > Self.capacity { pages.removeFirst(pages.count - Self.capacity) }
    }

    public mutating func next() -> PendingPage? { pages.isEmpty ? nil : pages.removeFirst() }

    public mutating func removeAll() { pages.removeAll() }

    /// Pages with no fingerprint yet, to embed by title while idle: open tabs first (history may
    /// not have them: it was cleared, or forgot them), then history, most recent first.
    public static func backfill(
        from history: BrowsingHistory, openTabs: [Tab] = [], index: SemanticIndex, skipping tried: Set<URL>, limit: Int
    ) -> [PendingPage] {
        var found: [PendingPage] = []
        var seen = Set<URL>()
        func take(_ url: URL, _ title: String) -> Bool {
            if !title.isEmpty, SemanticText.isIndexable(url), !index.contains(url), !tried.contains(url), seen.insert(url).inserted {
                found.append(PendingPage(url: url, title: title, text: ""))
            }
            return found.count < limit
        }
        for tab in openTabs {
            guard let url = tab.url else { continue }
            if !take(url, tab.title) { return found }
        }
        for entry in history.entries {
            if !take(entry.url, entry.title) { return found }
        }
        return found
    }

    /// The pages an index keeps: those in history, and those open in a tab even if history forgot them.
    public static func keptPages(history: BrowsingHistory, openTabs: [Tab]) -> Set<URL> {
        Set(history.entries.map(\.url)).union(openTabs.compactMap(\.url))
    }
}

/// Word stems for the words part of a search by meaning: folded (no case or accents), common
/// words left out, cut to their first five letters, so "guitar" and "guitars" (and often the same
/// word in another language) meet.
public enum SemanticTerms {
    public static let stemLength = 5
    /// More than this many stems a page adds little and costs space.
    public static let maxTerms = 200

    /// English and Spanish words too common to say anything about a page.
    static let stopWords: Set<String> = [
        "the", "and", "for", "with", "that", "this", "from", "your", "you", "are", "was", "how", "what", "why",
        "when", "where", "which", "who", "can", "has", "have", "not", "but", "all", "any", "about", "into", "out",
        "our", "its", "their", "they", "them", "will", "just", "more", "most", "best", "my", "get", "one",
        "los", "las", "del", "con", "para", "por", "una", "uno", "que", "como", "cual", "sus", "mas",  // english-check: ignore
        "este", "esta", "esto", "todo", "todos", "pero", "sin", "sobre", "entre", "tus", "nos", "les",  // english-check: ignore
    ]

    public static func stems(_ text: String) -> Set<String> {
        guard !text.isEmpty else { return [] }
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        var stems = Set<String>()
        for word in folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) where word.count >= 3 {
            let word = String(word)
            guard !stopWords.contains(word) else { continue }
            stems.insert(String(word.prefix(stemLength)))
            if stems.count == maxTerms { break }
        }
        return stems
    }
}
