import Foundation

/// Fills in the rest of an address as it's typed in ⌘T, like Safari: "wiki" becomes
/// "wikipedia.org", with the part that wasn't typed selected. Sites come from history and open
/// tabs, the most visited first. Built once when typing starts; each keystroke only compares
/// strings. Pure, so it's tested on Linux.
public struct AddressCompletion: Sendable {
    /// A site ("wikipedia.org") or a page ("github.com/apple/swift") that typing can complete to.
    struct Candidate: Sendable {
        /// Without the scheme or "www."; a page's path keeps its case.
        let text: String
        /// `text` lowercased, to match what's typed.
        let key: String
        let visits: Int
        let lastVisitedAt: Date
    }

    /// Best first: more visits, then the latest visit.
    let sites: [Candidate]
    let pages: [Candidate]

    public init(history: [HistoryEntry] = [], openPages: [URL] = []) {
        var sites: [String: Candidate] = [:]
        var pages: [String: Candidate] = [:]
        var opens: [String: Bool] = [:]
        let visited = history.map { ($0.url, $0.visitCount, $0.lastVisitedAt) } + openPages.map { ($0, 1, Date.distantPast) }
        for (url, visits, date) in visited {
            guard let site = Self.site(of: url), let scheme = url.scheme?.lowercased() else { continue }
            // Only what Return opens again as it was visited: "nas:5000" would search, and a site
            // visited over http would open with https.
            let names = Self.siteNames(site).filter { name in
                let key = scheme + "://" + name
                if let known = opens[key] { return known }
                let reopens = Self.opens(name, as: scheme)
                opens[key] = reopens
                return reopens
            }
            guard names.first == site else { continue }
            for name in names { Self.add(name, name, visits, date, to: &sites) }
            let path = url.path(percentEncoded: true)
            if path.count > 1 { Self.add(site + path, site + path.lowercased(), visits, date, to: &pages) }
        }
        self.sites = Self.ranked(sites)
        self.pages = Self.ranked(pages)
    }

    /// The field's text with the rest of the best site filled in, or nil when nothing fits.
    /// Keeps what was typed as it was typed ("Wiki" → "Wikipedia.org").
    public func completion(for typed: String) -> String? {
        guard !typed.isEmpty, !typed.contains(where: \.isWhitespace) else { return nil }
        var rest = Substring(typed.lowercased())
        for prefix in ["https://", "http://", "www."] where rest.hasPrefix(prefix) { rest = rest.dropFirst(prefix.count) }
        guard !rest.isEmpty, !rest.hasPrefix(".") else { return nil }
        let candidates = rest.contains("/") ? pages : sites
        for candidate in candidates where candidate.key.hasPrefix(rest) {
            // The typed site itself ranks first: Return opens what was typed.
            if candidate.key.count == rest.count { return nil }
            if Self.mayExtend(rest, to: candidate.key) { return typed + candidate.text.dropFirst(rest.count) }
        }
        return nil
    }

    /// Whether `typed` may be filled in to `key`. A whole host typed ("github.com") never turns
    /// into another, longer host a page got into the history with one visit
    /// ("github.com.attacker.example", "github.com-login.example", "github.company"): only into one
    /// of its ports or its country's site ("google.com" to "google.com.ar"). A whole IPv4 address
    /// never gets more digits.
    static func mayExtend(_ typed: Substring, to key: String) -> Bool {
        guard !typed.contains("/") else { return true }
        let tail = key.dropFirst(typed.count)
        let labels = typed.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count > 1, let last = labels.last, tail.first != ":" else { return true }
        if labels.count == 4, labels.allSatisfy({ UInt8($0) != nil }) { return false }
        if tail.first == "." {
            let country = tail.dropFirst().prefix { $0 != ":" }
            return country.count == 2 && country.allSatisfy(\.isLetter) && secondLevels.contains(last)
        }
        return !wholeTopLevelDomains.contains(last)
    }

    /// Top-level domains no other one starts with in practice: typed in full, the host is whole.
    /// ("co" isn't one: "github.co" still completes to "github.com".)
    private static let wholeTopLevelDomains: Set<Substring> = [
        "com", "net", "org", "edu", "gov", "mil", "int", "io", "info", "biz", "app", "dev", "ai", "me",
    ]

    /// A page's host and port, lowercased, without "www.": nil for addresses without a host.
    static func site(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host?.lowercased(), !host.isEmpty else { return nil }
        host = HostName.withoutWWW(host)
        return url.port.map { "\(host):\($0)" } ?? host
    }

    /// True when typing `name` opens it again with this scheme (`AddressInput.resolve`).
    static func opens(_ name: String, as scheme: String) -> Bool {
        guard case .url(let url)? = AddressInput.resolve(name) else { return false }
        return url.scheme?.lowercased() == scheme && site(of: url) == name
    }

    /// The site and the sites it belongs to, so "wiki" finds en.wikipedia.org as wikipedia.org.
    /// Stops before a country's second level ("co.uk", "com.ar"), which isn't a site of its own.
    static func siteNames(_ site: String) -> [String] {
        let labels = site.split(separator: ".")
        // An IP address (its last label is a number) has no parent sites.
        guard labels.count > 2, labels.last?.first?.isNumber == false else { return [site] }
        var names = [site]
        for start in 1...(labels.count - 2) {
            let parent = labels[start...]
            if parent.count == 2, isCountrySecondLevel(parent.first ?? "", tld: parent.last ?? "") { break }
            names.append(parent.joined(separator: "."))
        }
        return names
    }

    private static let secondLevels: Set<Substring> = ["co", "com", "net", "org", "gov", "gob", "edu", "ac", "or", "ne", "go"]

    private static func isCountrySecondLevel(_ label: Substring, tld: Substring) -> Bool {
        tld.prefix(while: { $0 != ":" }).count == 2 && secondLevels.contains(label)
    }

    private static func add(_ text: String, _ key: String, _ visits: Int, _ date: Date, to table: inout [String: Candidate]) {
        // A path that lowercases to another length can't be filled in letter for letter.
        guard key.count == text.count else { return }
        let known = table[key]
        table[key] = Candidate(text: known?.text ?? text, key: key, visits: (known?.visits ?? 0) + visits,
                               lastVisitedAt: max(known?.lastVisitedAt ?? .distantPast, date))
    }

    private static func ranked(_ table: [String: Candidate]) -> [Candidate] {
        table.values.sorted { a, b in
            if a.visits != b.visits { return a.visits > b.visits }
            if a.lastVisitedAt != b.lastVisitedAt { return a.lastVisitedAt > b.lastVisitedAt }
            return a.key < b.key
        }
    }
}

/// Decides when the field completes: only when something was typed at the end, never after
/// deleting. Remembers the part that was typed, so its own fill-in isn't taken for typing.
public struct AddressAutofill: Sendable, Equatable {
    /// What was typed, without the part filled in.
    public private(set) var typed: String
    /// The whole text of the last fill-in, until something else is typed.
    public private(set) var filled: String?

    /// - Parameter text: what the field opened with, like the current page's address.
    public init(text: String = "") {
        typed = text
    }

    /// Call on every change of the field. Returns the whole text to show, with everything after
    /// `typed` selected, or nil to leave the field as it is.
    public mutating func textChanged(_ text: String, completion: AddressCompletion) -> String? {
        if text == filled { return nil }
        let previous = typed
        typed = text
        filled = nil
        // Same text, or text cut from the end (Delete, or the fill-in deleted): don't fill it back.
        guard text != previous, !previous.hasPrefix(text), let full = completion.completion(for: text) else { return nil }
        filled = full
        return full
    }

    /// The field took something else than the fill-in (an input method, the cursor elsewhere).
    public mutating func cancelFill() {
        filled = nil
    }
}
