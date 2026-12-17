import Foundation

/// Fills in the rest of an address as it's typed in ⌘T, like Safari: "wiki" becomes
/// "wikipedia.org", with the part that wasn't typed selected. Sites come from history and open
/// tabs, the most visited first. Built once when typing starts; each keystroke only compares
/// strings. Pure, so it's tested on Linux.
public struct AddressCompletion: Sendable {
    /// A site ("wikipedia.org") or a page ("github.com/apple/swift") that typing can complete to.
    struct Candidate: Sendable {
        /// Lowercased, without the scheme or "www.".
        let text: String
        let visits: Int
        let lastVisitedAt: Date
    }

    /// Best first: more visits, then the latest visit.
    let sites: [Candidate]
    let pages: [Candidate]

    public init(history: [HistoryEntry] = [], openPages: [URL] = []) {
        var sites: [String: Candidate] = [:]
        var pages: [String: Candidate] = [:]
        let visited = history.map { ($0.url, $0.visitCount, $0.lastVisitedAt) } + openPages.map { ($0, 1, Date.distantPast) }
        for (url, visits, date) in visited {
            guard let site = Self.site(of: url) else { continue }
            for name in Self.siteNames(site) { Self.add(name, visits, date, to: &sites) }
            let page = AddressInput.display(url).lowercased()
            let trimmed = page.hasPrefix("www.") ? String(page.dropFirst(4)) : page
            if trimmed.count > site.count { Self.add(trimmed, visits, date, to: &pages) }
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
        guard let match = candidates.first(where: { $0.text.count > rest.count && $0.text.hasPrefix(rest) }) else { return nil }
        return typed + match.text.dropFirst(rest.count)
    }

    /// A page's host and port, lowercased, without "www.": nil for addresses without a host.
    static func site(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        return url.port.map { "\(host):\($0)" } ?? host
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

    private static func add(_ text: String, _ visits: Int, _ date: Date, to table: inout [String: Candidate]) {
        let known = table[text]
        table[text] = Candidate(text: text, visits: (known?.visits ?? 0) + visits,
                                lastVisitedAt: max(known?.lastVisitedAt ?? .distantPast, date))
    }

    private static func ranked(_ table: [String: Candidate]) -> [Candidate] {
        table.values.sorted { a, b in
            if a.visits != b.visits { return a.visits > b.visits }
            if a.lastVisitedAt != b.lastVisitedAt { return a.lastVisitedAt > b.lastVisitedAt }
            return a.text < b.text
        }
    }
}

/// Decides when the field completes: only when something was typed at the end, never after
/// deleting. Remembers the part that was typed, so its own fill-in isn't taken for typing.
public struct AddressAutofill: Sendable, Equatable {
    /// What was typed, without the part filled in.
    public private(set) var typed: String
    private var filled: String?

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
