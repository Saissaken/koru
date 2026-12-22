import Foundation

// Watched pages: Koru checks a page in the background and tells you when something you asked
// for happens, like "price below 80" or "back in stock". The rules here are pure, so they're
// tested on Linux. The app loads the page, and Apple's on-device model judges conditions these
// rules can't read.

/// One page Koru checks for you.
public struct PageWatch: Codable, Hashable, Sendable, Identifiable {
    public static let defaultMinutes = 60
    public static let minutesRange = 15...1440
    /// The page text kept to compare the next check with, in characters.
    public static let baselineLimit = 20_000

    public var id: UUID
    public var url: URL
    public var title: String
    /// The profile whose sign-ins load the page.
    public var profileID: UUID
    /// In your words, like "price below 80" or "back in stock". Nil: any change.
    public var condition: String?
    public var everyMinutes: Int
    public var createdAt: Date
    public var lastCheckedAt: Date?
    /// The page's text at the last check, normalized and shortened.
    public var baseline: String
    /// When a condition was met. A watch with a condition stops then; one without keeps going.
    public var finishedAt: Date?
    /// The last time Koru told you about this page.
    public var notifiedAt: Date?
    /// Checks that failed in a row. Each one doubles the wait, up to 8 times the interval.
    public var failures: Int
    /// An agent added it. Agents see, check and remove only these, never the user's watches.
    /// Optional so lists saved before it still load.
    public var addedByAgent: Bool?

    public init(
        id: UUID = UUID(), url: URL, title: String, profileID: UUID, condition: String?,
        everyMinutes: Int = PageWatch.defaultMinutes, createdAt: Date = Date(), baseline: String = "", addedByAgent: Bool = false
    ) {
        self.id = id
        self.url = url
        self.title = title
        self.profileID = profileID
        let trimmed = condition?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.condition = trimmed?.isEmpty == false ? trimmed : nil
        self.everyMinutes = min(max(everyMinutes, Self.minutesRange.lowerBound), Self.minutesRange.upperBound)
        self.createdAt = createdAt
        self.baseline = String(baseline.prefix(Self.baselineLimit))
        failures = 0
        self.addedByAgent = addedByAgent ? true : nil
    }

    public var isFinished: Bool { finishedAt != nil }
    public var rule: WatchCondition { WatchCondition(condition) }

    /// When the next check should run.
    public var nextCheck: Date {
        guard let lastCheckedAt else { return createdAt }
        let backoff = Double(1 << min(failures, 3))
        return lastCheckedAt.addingTimeInterval(Double(everyMinutes) * 60 * backoff)
    }

    public func isDue(at now: Date) -> Bool { !isFinished && now >= nextCheck }

    /// Records a successful check: the new text becomes the baseline. A met condition finishes the watch.
    public mutating func checked(text: String, title newTitle: String?, outcome: WatchOutcome?, at now: Date) {
        lastCheckedAt = now
        failures = 0
        baseline = String(text.prefix(Self.baselineLimit))
        if let newTitle, !newTitle.isEmpty { title = newTitle }
        guard outcome != nil else { return }
        notifiedAt = now
        if condition != nil { finishedAt = now }
    }

    public mutating func failed(at now: Date) {
        lastCheckedAt = now
        failures += 1
    }
}

/// Every watched page, saved as `PageWatches.json`.
public struct PageWatchList: Codable, Hashable, Sendable {
    public static let maxWatches = 50
    public private(set) var watches: [PageWatch] = []

    public init(_ watches: [PageWatch] = []) { self.watches = watches }

    public var isEmpty: Bool { watches.isEmpty }
    /// Watches still running.
    public var active: [PageWatch] { watches.filter { !$0.isFinished } }

    public func watch(_ id: UUID) -> PageWatch? { watches.first { $0.id == id } }

    /// Adds a watch. The same page, profile and condition replaces the older one.
    /// Refused past `maxWatches` running watches, so background work stays small.
    @discardableResult
    public mutating func add(_ watch: PageWatch) -> Bool {
        watches.removeAll { $0.url == watch.url && $0.profileID == watch.profileID && $0.condition == watch.condition }
        guard active.count < Self.maxWatches else { return false }
        watches.append(watch)
        return true
    }

    @discardableResult
    public mutating func remove(_ id: UUID) -> PageWatch? {
        guard let index = watches.firstIndex(where: { $0.id == id }) else { return nil }
        return watches.remove(at: index)
    }

    /// Removes the watches of a profile that no longer exists, and finished ones older than a week.
    public mutating func prune(keeping profiles: Set<UUID>, now: Date) {
        watches.removeAll { watch in
            !profiles.contains(watch.profileID) || (watch.finishedAt.map { now.timeIntervalSince($0) > 7 * 86_400 } ?? false)
        }
    }

    public mutating func update(_ id: UUID, _ change: (inout PageWatch) -> Void) {
        guard let index = watches.firstIndex(where: { $0.id == id }) else { return }
        change(&watches[index])
    }

    /// The watches to check now, the most overdue first.
    public func due(at now: Date) -> [PageWatch] {
        watches.filter { $0.isDue(at: now) }.sorted { $0.nextCheck < $1.nextCheck }
    }
}

// MARK: - What happened

/// Why Koru tells you about a page.
public enum WatchOutcome: Hashable, Sendable {
    /// The page changed; `sample` is a line that's new.
    case changed(sample: String)
    case priceChanged(from: WatchPrice, to: WatchPrice)
    /// The price is now past the amount you named.
    case priceReached(WatchPrice)
    case textAppeared(String)
    case backInStock
    /// Apple's on-device model said the condition is met, in its words.
    case judged(String)
}

/// A condition in plain language, read by simple rules. Conditions these rules can't read are
/// `.custom`: Apple's on-device model judges them, or, without it, any change counts.
public enum WatchCondition: Hashable, Sendable {
    case anyChange
    case priceDrops
    case priceRises
    case priceChanges
    case priceBelow(Decimal)
    case priceAbove(Decimal)
    case backInStock
    case textAppears(String)
    case custom(String)

    public init(_ raw: String?) {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        if lower.isEmpty || ["any change", "changes", "change", "anything changes", "it changes"].contains(lower) {
            self = .anyChange
            return
        }
        if let quoted = Self.quoted(in: text) {
            self = .textAppears(quoted)
            return
        }
        if let amount = Self.amount(after: ["below", "under", "less than", "cheaper than", "at most", "<"], in: lower) {
            self = .priceBelow(amount)
            return
        }
        if let amount = Self.amount(after: ["above", "over", "more than", "at least", ">"], in: lower) {
            self = .priceAbove(amount)
            return
        }
        if Self.has(["in stock", "available", "restock", "back in"], lower) {
            self = .backInStock
            return
        }
        let isAboutPrice = Self.has(["price", "cost", "cheaper", "discount", "sale", "deal"], lower)
        if isAboutPrice, Self.has(["drop", "drops", "down", "lower", "lowers", "cheaper", "fall", "falls", "decrease", "decreases", "discount", "discounted", "sale", "deal", "reduced"], lower) {
            self = .priceDrops
        } else if isAboutPrice, Self.has(["rise", "rises", "up", "higher", "increase", "increases", "raised"], lower) {
            self = .priceRises
        } else if isAboutPrice {
            self = .priceChanges
        } else if let rest = Self.rest(after: ["says ", "shows ", "mentions ", "contains ", "lists "], in: text) {
            self = .textAppears(rest)
        } else {
            self = .custom(text)
        }
    }

    /// Whether the rules read it exactly, so the on-device model isn't needed.
    public var isStructured: Bool {
        if case .custom = self { false } else { true }
    }

    /// Checks the condition against the page's text before and after. Nil: not met.
    /// With no earlier text, only conditions that don't need one (a price below 80) can be met.
    public func evaluate(old: String, new: String) -> WatchOutcome? {
        let diff = PageWatchDiff(old: old, new: new)
        let hasBaseline = !old.isEmpty
        switch self {
        case .anyChange, .custom:
            guard hasBaseline, let sample = diff.added.first ?? diff.removed.first else { return nil }
            return .changed(sample: String(sample.prefix(160)))
        case .priceDrops, .priceRises, .priceChanges:
            guard hasBaseline, let before = WatchPriceScan.mainPrice(in: old), let after = WatchPriceScan.mainPrice(in: new),
                  before.amount != after.amount else { return nil }
            if self == .priceDrops, after.amount > before.amount { return nil }
            if self == .priceRises, after.amount < before.amount { return nil }
            return .priceChanged(from: before, to: after)
        case .priceBelow(let target):
            guard let price = WatchPriceScan.mainPrice(in: new), price.amount < target else { return nil }
            return .priceReached(price)
        case .priceAbove(let target):
            guard let price = WatchPriceScan.mainPrice(in: new), price.amount > target else { return nil }
            return .priceReached(price)
        case .backInStock:
            let lower = new.lowercased()
            let soldOut = ["out of stock", "sold out", "unavailable", "currently not available", "notify me when available"]
            guard !soldOut.contains(where: lower.contains) else { return nil }
            let wasSoldOut = soldOut.contains(where: old.lowercased().contains)
            let says = ["in stock", "add to cart", "add to bag", "add to basket", "buy now"].contains(where: lower.contains)
            return hasBaseline && wasSoldOut && says ? .backInStock : nil
        case .textAppears(let wanted):
            let needle = wanted.lowercased()
            guard new.lowercased().contains(needle), !old.lowercased().contains(needle) || !hasBaseline else { return nil }
            return .textAppeared(wanted)
        }
    }

    private static func has(_ words: [String], _ text: String) -> Bool {
        let padded = " " + String(text.map { $0.isLetter || $0.isNumber ? $0 : " " }) + " "
        return words.contains { padded.contains(" \($0) ") }
    }

    private static func quoted(in text: String) -> String? {
        for (open, close) in [("\"", "\""), ("\u{201C}", "\u{201D}"), ("'", "'")] {
            guard let start = text.range(of: open), let end = text.range(of: close, range: start.upperBound..<text.endIndex) else { continue }
            let inside = text[start.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespaces)
            if !inside.isEmpty { return inside }
        }
        return nil
    }

    private static func amount(after words: [String], in lower: String) -> Decimal? {
        for word in words {
            let boundary = word.first?.isLetter == true ? "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b" : NSRegularExpression.escapedPattern(for: word)
            guard let range = lower.range(of: boundary, options: .regularExpression) else { continue }
            if let price = WatchPriceScan.prices(in: String(lower[range.upperBound...])).first { return price.amount }
            if let number = WatchPriceScan.number(in: String(lower[range.upperBound...])) { return number }
        }
        return nil
    }

    private static func rest(after prefixes: [String], in text: String) -> String? {
        let lower = text.lowercased()
        for prefix in prefixes {
            guard let range = lower.range(of: prefix) else { continue }
            let offset = lower.distance(from: lower.startIndex, to: range.upperBound)
            let rest = String(text.dropFirst(offset)).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            if !rest.isEmpty { return rest }
        }
        return nil
    }
}

// MARK: - Page text

/// Page text, cleaned up so the same page compares equal from one check to the next.
public enum PageWatchText {
    /// One trimmed line per line of text, blank lines and clock-like lines ("10:42", "5 minutes ago") dropped.
    public static func normalized(_ raw: String, limit: Int = PageWatch.baselineLimit) -> String {
        var out: [Substring] = []
        var count = 0
        for line in raw.split(whereSeparator: \.isNewline) {
            let collapsed = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !collapsed.isEmpty, !isNoise(collapsed) else { continue }
            count += collapsed.count + 1
            if count > limit { break }
            out.append(Substring(collapsed))
        }
        return out.joined(separator: "\n")
    }

    static func isNoise(_ line: String) -> Bool {
        let lower = line.lowercased()
        if lower.range(of: #"^\d{1,2}:\d{2}(:\d{2})?\s*(am|pm)?$"#, options: .regularExpression) != nil { return true }
        if lower.range(of: #"^(updated\s+)?\d+\s+(second|minute|hour)s?\s+ago$"#, options: .regularExpression) != nil { return true }
        return lower == "just now"
    }
}

/// Lines added and removed between two versions of a page's text.
public struct PageWatchDiff: Hashable, Sendable {
    public var added: [String]
    public var removed: [String]

    public init(old: String, new: String) {
        let before = old.split(separator: "\n").map(String.init)
        let after = new.split(separator: "\n").map(String.init)
        added = Self.lines(of: after, missingFrom: before)
        removed = Self.lines(of: before, missingFrom: after)
    }

    /// Lines of `lines` that `other` doesn't have, counting repeated lines.
    private static func lines(of lines: [String], missingFrom other: [String]) -> [String] {
        var remaining = Dictionary(other.map { ($0, 1) }, uniquingKeysWith: +)
        return lines.filter { line in
            guard let count = remaining[line], count > 0 else { return true }
            remaining[line] = count - 1
            return false
        }
    }

    public var isEmpty: Bool { added.isEmpty && removed.isEmpty }

    /// What changed, short enough for a small model's context: removed lines with "-", added with "+".
    public func summary(limit: Int = 3_000) -> String {
        var text = ""
        for line in removed.map({ "- \($0)" }) + added.map({ "+ \($0)" }) {
            guard text.count + line.count < limit else { break }
            text += line + "\n"
        }
        return text
    }
}

// MARK: - Prices

/// A price as the page wrote it, and its amount.
public struct WatchPrice: Hashable, Sendable {
    public var amount: Decimal
    /// As on the page, like "$79.99" or "79,99 €".
    public var text: String
}

/// Finds prices in page text: a currency symbol or code before or after a number.
public enum WatchPriceScan {
    private static let currency = #"(?:US\$|R\$|A\$|C\$|NZ\$|HK\$|\$|€|£|¥|₹|₩|₺|zł|kr|CHF|USD|EUR|GBP|ARS|MXN|BRL|CAD|AUD|JPY)"#
    private static let amountPattern = #"\d{1,3}(?:[.,\x{00A0} ]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?"#
    // Built once; NSRegularExpression is Sendable.
    private static let pattern = try? NSRegularExpression(
        pattern: "\(currency)[ \\x{00A0}]?(\(amountPattern))|(\(amountPattern))[ \\x{00A0}]?\(currency)", options: [.caseInsensitive]
    )

    public static func prices(in text: String, limit: Int = 20) -> [WatchPrice] {
        guard let pattern else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var found: [WatchPrice] = []
        for match in pattern.matches(in: text, range: range) {
            let group = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
            guard let numberRange = Range(group, in: text), let whole = Range(match.range, in: text),
                  let amount = parse(String(text[numberRange])), amount > 0 else { continue }
            found.append(WatchPrice(amount: amount, text: String(text[whole]).trimmingCharacters(in: .whitespaces)))
            if found.count >= limit { break }
        }
        return found
    }

    /// The page's main price: the first one that isn't zero (an empty cart), which on a product page is the product's.
    public static func mainPrice(in text: String) -> WatchPrice? { prices(in: text, limit: 1).first }

    /// A bare number, like the 80 in "below 80".
    static func number(in text: String) -> Decimal? {
        guard let range = text.range(of: amountPattern, options: .regularExpression) else { return nil }
        return parse(String(text[range]))
    }

    /// "1.234,56", "1,234.56", "1 234" and "79" as amounts. A last separator with one or two
    /// digits after it is the decimal point; the others group thousands.
    static func parse(_ raw: String) -> Decimal? {
        let cleaned = raw.replacingOccurrences(of: "\u{00A0}", with: "").replacingOccurrences(of: " ", with: "")
        var digits = cleaned
        if let last = cleaned.lastIndex(where: { $0 == "." || $0 == "," }) {
            let decimals = cleaned[cleaned.index(after: last)...]
            let integer = cleaned[..<last].filter(\.isNumber)
            digits = (1...2).contains(decimals.count) ? "\(integer).\(decimals)" : integer + decimals
        }
        return Decimal(string: digits, locale: Locale(identifier: "en_US_POSIX"))
    }
}

// MARK: - The command bar

public enum PageWatchRequest {
    private static let prefixes = [
        "notify me when ", "notify me if ", "tell me when ", "tell me if ", "alert me when ", "alert me if ",
        "let me know when ", "let me know if ", "watch for ", "watch until ", "watch ",
    ]
    private static let pageWords = ["this page ", "the page ", "page "]
    private static let joiners = ["for ", "until ", "when ", "if "]

    /// The condition in what was typed in ⌘T, like "price below 80" in "watch price below 80".
    /// Nil when the text doesn't ask to watch, or names no condition ("watch this page").
    public static func condition(fromTyped raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines) + " "
        guard let prefix = prefixes.first(where: { text.lowercased().hasPrefix($0) }) else { return nil }
        text = String(text.dropFirst(prefix.count))
        for words in [pageWords, joiners] {
            if let word = words.first(where: { text.lowercased().hasPrefix($0) }) { text = String(text.dropFirst(word.count)) }
        }
        let condition = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return condition.isEmpty || condition.lowercased() == "page" ? nil : condition
    }
}
