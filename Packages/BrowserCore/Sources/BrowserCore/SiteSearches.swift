import Foundation

/// A search sent with a site's own search box, as the page reported it: where the form goes,
/// its fields, and which one held the words.
public struct SearchFormSubmission: Sendable, Equatable {
    public var page: URL
    /// The form's action, without its query.
    public var action: URL
    /// Every field the form sends, in order, the search field included.
    public var fields: [(name: String, value: String)]
    public var searchField: String

    public init(page: URL, action: URL, fields: [(name: String, value: String)], searchField: String) {
        self.page = page
        self.action = action
        self.fields = fields
        self.searchField = searchField
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.page == b.page && a.action == b.action && a.searchField == b.searchField
            && a.fields.map(\.name) == b.fields.map(\.name) && a.fields.map(\.value) == b.fields.map(\.value)
    }
}

/// The searches ⌘T learned from the sites you searched on: search amazon.com once with its own
/// box, and "amazon" then Tab searches it from ⌘T. Only after Tab: a plain "amazon desk lamp"
/// still goes to your search engine, since site names are common words. Kept per profile, never
/// in a private window, and cleared with the history. Pure, so it's tested on Linux.
public struct SiteSearches: Codable, Sendable, Equatable {
    public static let maxSites = 200
    /// A field value this long is an id or a token, not part of the site's search address.
    /// (Hidden fields never reach here: the page script leaves them out.)
    static let maxKeptValueLength = 24

    /// Latest first. Each is a shortcut whose keyword is the site's name ("amazon").
    public private(set) var shortcuts: [SearchShortcut] = []

    public init(shortcuts: [SearchShortcut] = []) {
        self.shortcuts = shortcuts
    }

    /// Learns the site's search from a form sent on it. False when it isn't one: another site's
    /// form, not https, or a search address that can't be rebuilt.
    @discardableResult
    public mutating func learn(_ form: SearchFormSubmission) -> Bool {
        guard let shortcut = Self.shortcut(for: form) else { return false }
        shortcuts.removeAll { $0.keyword == shortcut.keyword }
        shortcuts.insert(shortcut, at: 0)
        if shortcuts.count > Self.maxSites { shortcuts.removeLast(shortcuts.count - Self.maxSites) }
        return true
    }

    public mutating func clear() { shortcuts.removeAll() }

    /// Forgets the searches learned on these pages' sites: clearing part of the history forgets
    /// what was searched there too.
    public mutating func forgetSites(of pages: [URL]) {
        let sites = Set(pages.compactMap(Self.domain(of:)))
        guard !sites.isEmpty else { return }
        shortcuts.removeAll { sites.contains($0.name) }
    }

    /// Forgets one site's search. False when none has this keyword.
    @discardableResult
    public mutating func forget(_ rawKeyword: String) -> Bool {
        guard let keyword = SearchShortcut.normalizedKeyword(rawKeyword), shortcuts.contains(where: { $0.keyword == keyword }) else { return false }
        shortcuts.removeAll { $0.keyword == keyword }
        return true
    }

    /// Hosting where anyone gets a subdomain: one person's page there isn't the host's search,
    /// and must not take its name ("github" from someone.github.io).
    static let sharedHosts: Set<String> = [
        "github.io", "gitlab.io", "blogspot.com", "wordpress.com", "tumblr.com", "substack.com", "medium.com",
        "vercel.app", "netlify.app", "pages.dev", "workers.dev", "herokuapp.com", "web.app", "firebaseapp.com",
        "appspot.com", "glitch.me", "azurewebsites.net", "cloudfront.net", "amazonaws.com", "onrender.com",
        "fly.dev", "repl.co", "replit.app", "neocities.org", "wixsite.com", "weebly.com", "squarespace.com",
        "myshopify.com", "carrd.co", "notion.site", "framer.website", "webflow.io", "surge.sh", "ngrok.io", "ngrok-free.app",
    ]

    static func shortcut(for form: SearchFormSubmission) -> SearchShortcut? {
        guard form.action.scheme?.lowercased() == "https", form.page.scheme?.lowercased() == "https",
              let site = domain(of: form.action), site == domain(of: form.page), !sharedHosts.contains(site),
              let keyword = site.split(separator: ".").first.map(String.init),
              form.fields.contains(where: { $0.name == form.searchField }),
              var components = URLComponents(url: form.action, resolvingAgainstBaseURL: false) else { return nil }
        let marker = "KORUSEARCHTERMS"
        components.queryItems = form.fields.compactMap { field in
            if field.name == form.searchField { return URLQueryItem(name: field.name, value: marker) }
            return field.value.count > maxKeptValueLength ? nil : URLQueryItem(name: field.name, value: field.value)
        }
        guard let address = components.url?.absoluteString, address.components(separatedBy: marker).count == 2 else { return nil }
        let shortcut = SearchShortcut(keyword: keyword, name: site, template: address.replacingOccurrences(of: marker, with: SearchShortcut.placeholder))
        return shortcut.url(for: "test") == nil ? nil : shortcut
    }

    /// The site a page belongs to, like "amazon.com" for www.amazon.com or "wikipedia.org" for en.wikipedia.org.
    static func domain(of url: URL) -> String? {
        AddressCompletion.site(of: url).flatMap { AddressCompletion.siteNames($0).last }
    }
}

extension SearchShortcutSettings {
    /// These shortcuts, then the learned sites that no shortcut has yet, by keyword or by site.
    /// Never saved: the learned ones live with the profile's history.
    public func including(_ learned: SiteSearches) -> SearchShortcutSettings {
        let current = all
        let keywords = Set(current.map(\.keyword))
        let sites = Set(current.compactMap(\.domain))
        var merged = self
        merged.custom += learned.shortcuts.filter { !keywords.contains($0.keyword) && !($0.domain.map(sites.contains) ?? false) }
        return merged
    }

    /// The site search Tab starts in ⌘T for what's typed: a keyword ("yt", or "amazon" for a
    /// learned site) or a site's address ("amazon.com", as the address completion fills it in).
    /// Nil while the text has a space: the search has started.
    public func tabTarget(for raw: String) -> SearchShortcut? {
        guard !raw.contains(where: \.isWhitespace), let typed = SearchShortcut.normalizedKeyword(raw) else { return nil }
        var text = Substring(typed)
        for prefix in ["https://", "http://", "www."] where text.hasPrefix(prefix) { text = text.dropFirst(prefix.count) }
        while text.hasSuffix("/") { text = text.dropLast() }
        let shortcuts = all
        if let shortcut = shortcuts.first(where: { $0.keyword == text }) { return shortcut }
        // "youtube.com", then "youtube": the site of a shortcut with another keyword.
        return shortcuts.first { $0.domain == String(text) }
            ?? shortcuts.first { $0.domain?.split(separator: ".").first == text }
    }
}

extension SearchShortcut {
    /// The site it searches, like "youtube.com".
    var domain: String? {
        URL(string: template.replacingOccurrences(of: Self.placeholder, with: "x")).flatMap(SiteSearches.domain)
    }
}
