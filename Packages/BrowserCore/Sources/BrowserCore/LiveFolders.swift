import Foundation

// Live folders: a sidebar folder that fills itself from GitHub (your pull requests, review
// requests, issues) or an RSS/Atom feed. The rules are pure, so they're tested on Linux. The app
// downloads the source every 30 minutes and opens or closes the folder's tabs from `update`.

/// Where a live folder's items come from.
public enum LiveFolderSource: Codable, Hashable, Sendable {
    /// GitHub's public search, for the person with this login. No token is stored.
    case github(login: String, query: GitHubQuery)
    /// An RSS or Atom feed.
    case feed(URL)

    /// What a GitHub live folder lists.
    public enum GitHubQuery: String, Codable, Hashable, Sendable, CaseIterable {
        /// Open pull requests the person wrote.
        case pullRequests
        /// Open pull requests waiting for the person's review.
        case reviewRequests
        /// Open issues assigned to the person.
        case issues

        /// The name a folder gets when none is given.
        public var folderName: String {
            switch self {
            case .pullRequests: "Pull Requests"
            case .reviewRequests: "Review Requests"
            case .issues: "Issues"
            }
        }

        /// Reads "prs", "reviews", "issues" and the case names.
        public init?(typed: String?) {
            let text = (typed ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            switch text {
            case "pullrequests", "pull requests", "prs", "pr", "pulls": self = .pullRequests
            case "reviewrequests", "review requests", "reviews", "review": self = .reviewRequests
            case "issues", "issue": self = .issues
            default: return nil
            }
        }

        func qualifiers(login: String) -> String {
            switch self {
            case .pullRequests: "is:pr is:open archived:false author:\(login)"
            case .reviewRequests: "is:pr is:open archived:false review-requested:\(login)"
            case .issues: "is:issue is:open archived:false assignee:\(login)"
            }
        }
    }

    /// The address Koru downloads. GitHub's search API answers without a token for public work.
    public var requestURL: URL {
        switch self {
        case let .github(login, query):
            var components = URLComponents()
            components.scheme = "https"
            components.host = "api.github.com"
            components.path = "/search/issues"
            components.queryItems = [
                URLQueryItem(name: "q", value: query.qualifiers(login: login)),
                URLQueryItem(name: "sort", value: "updated"),
                URLQueryItem(name: "order", value: "desc"),
                URLQueryItem(name: "per_page", value: String(LiveFolder.maxItems)),
            ]
            // `url` is only nil for a malformed path, and this one is fixed.
            return components.url ?? URL(fileURLWithPath: "/")
        case let .feed(url):
            return url
        }
    }

    /// The name a new folder gets when none is given.
    public var folderName: String {
        switch self {
        case let .github(_, query): query.folderName
        case let .feed(url): url.host.map { HostName.withoutWWW($0) } ?? "Feed"
        }
    }

    /// Reads what's downloaded from `requestURL`.
    public func items(from data: Data) throws -> [LiveItem] {
        switch self {
        case .github: try GitHubSearchResult.items(from: data)
        case let .feed(url): try FeedParser.parse(data, baseURL: url).items
        }
    }

    /// A GitHub login as typed: "@octocat" or "octocat". Nil unless it's a valid login (letters,
    /// digits and single hyphens, at most 39), so nothing else reaches the search query.
    public static func githubLogin(_ raw: String?) -> String? {
        var login = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if login.hasPrefix("@") { login.removeFirst() }
        guard (1...39).contains(login.count), !login.hasPrefix("-"), !login.hasSuffix("-"), !login.contains("--") else { return nil }
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        return login.allSatisfy(allowed.contains) ? login : nil
    }

    /// A feed address as typed: https, or http, with a host. "example.com/feed" gets https.
    public static func feedURL(_ raw: String?) -> URL? {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        let withScheme = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: withScheme), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host?.isEmpty == false else { return nil }
        return url
    }
}

/// One thing a live folder lists: a pull request, an issue or a feed entry.
public struct LiveItem: Hashable, Sendable {
    public var url: URL
    public var title: String
    /// The address is what tells items apart.
    public var id: String { url.absoluteString }

    public init(url: URL, title: String) {
        self.url = url
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmed.isEmpty ? (url.host ?? url.absoluteString) : trimmed
    }

    /// Only web pages: a feed can't make Koru open a file or another app.
    static func webURL(_ text: String?, relativeTo base: URL? = nil) -> URL? {
        let trimmed = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed, relativeTo: base)?.absoluteURL,
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host != nil else { return nil }
        return url
    }
}

/// A folder's live source and what it last showed. Saved with the folder.
public struct LiveFolder: Codable, Hashable, Sendable {
    public static let refreshMinutes = 30
    /// The most items a folder shows, newest first.
    public static let maxItems = 25

    public var source: LiveFolderSource
    public var lastCheckedAt: Date?
    /// Checks that failed in a row. Each one doubles the wait, up to 8 times.
    public var failures = 0
    /// The items of the last check, in order. Their tabs are the folder's own.
    public var itemIDs: [String] = []
    /// Items that came in since the person last looked: their tabs get a dot.
    public var unseen: Set<String> = []

    public init(source: LiveFolderSource) {
        self.source = source
    }

    /// When the next check should run: right away for a new folder.
    public var nextCheck: Date? {
        guard let lastCheckedAt else { return nil }
        let backoff = Double(1 << min(failures, 3))
        return lastCheckedAt.addingTimeInterval(Double(Self.refreshMinutes) * 60 * backoff)
    }

    public func isDue(at now: Date) -> Bool { nextCheck.map { now >= $0 } ?? true }

    /// Whether a tab of the folder shows the dot of a new item.
    public func isNew(_ tab: Tab) -> Bool {
        guard let url = tab.url else { return false }
        return unseen.contains(url.absoluteString)
    }

    /// The person opened the tab: its dot goes away.
    public mutating func markSeen(_ url: URL?) {
        guard let url else { return }
        unseen.remove(url.absoluteString)
    }

    public mutating func failed(at now: Date) {
        lastCheckedAt = now
        failures += 1
    }

    /// What a check changes in the folder: tabs to open for new items, in the source's order,
    /// and tabs to close for items that left it (merged, closed, dropped off the feed).
    public struct Changes: Equatable, Sendable {
        public var open: [LiveItem] = []
        public var close: [Tab.ID] = []
        public var isEmpty: Bool { open.isEmpty && close.isEmpty }

        public init(open: [LiveItem] = [], close: [Tab.ID] = []) {
            self.open = open
            self.close = close
        }
    }

    /// Records a check that downloaded `items`, given the tabs now in the folder. Items seen
    /// before don't come back once their tab is closed; tabs the person put in the folder, or
    /// moved to another page, are never closed. The first check adds no dots.
    public mutating func update(with items: [LiveItem], tabs: [Tab], at now: Date) -> Changes {
        var fetched: [LiveItem] = []
        var fetchedIDs = Set<String>()
        for item in items where fetched.count < Self.maxItems && fetchedIDs.insert(item.id).inserted {
            fetched.append(item)
        }
        let known = Set(itemIDs)
        let isFirst = lastCheckedAt == nil
        let openURLs = Set(tabs.compactMap { $0.url?.absoluteString })
        let arrived = fetched.filter { !known.contains($0.id) }
        var changes = Changes()
        changes.open = arrived.filter { !openURLs.contains($0.id) }
        changes.close = tabs.filter { tab in
            guard !tab.isPinned, let url = tab.url?.absoluteString else { return false }
            return known.contains(url) && !fetchedIDs.contains(url)
        }.map(\.id)
        unseen = unseen.intersection(fetchedIDs)
        if !isFirst { unseen.formUnion(arrived.map(\.id)) }
        itemIDs = fetched.map(\.id)
        lastCheckedAt = now
        failures = 0
        return changes
    }
}

/// GitHub's issue search answer: `{"items": [{"html_url": ..., "title": ...}]}`.
enum GitHubSearchResult {
    private struct Response: Decodable {
        var items: [Item]
    }

    private struct Item: Decodable {
        var html_url: String
        var title: String
    }

    static func items(from data: Data) throws -> [LiveItem] {
        try JSONDecoder().decode(Response.self, from: data).items.compactMap { item in
            LiveItem.webURL(item.html_url).map { LiveItem(url: $0, title: item.title) }
        }
    }
}

extension TabList {
    /// The live folders, in the sidebar's order.
    public var liveFolders: [TabFolder] { allFolders.filter { $0.live != nil } }

    /// Adds an empty live folder at the end and returns its name: `name`, or one from the
    /// source, numbered when taken. Its first check fills it.
    @discardableResult
    public mutating func createLiveFolder(named name: String? = nil, source: LiveFolderSource) -> String {
        let created = createFolder(named: TabFolder.name(name) ?? source.folderName)
        if let i = folders.firstIndex(where: { $0.name == created }) { folders[i].live = LiveFolder(source: source) }
        return created
    }

    /// Changes a live folder's state. False when there's no such live folder.
    @discardableResult
    public mutating func updateLiveFolder(_ name: String, _ change: (inout LiveFolder) -> Void) -> Bool {
        var all = allFolders
        guard let i = all.firstIndex(where: { $0.name == name }), var live = all[i].live else { return false }
        change(&live)
        all[i].live = live
        folders = all
        return true
    }

    /// The tabs filed right in a folder, not in the folders inside it.
    public func tabsFiled(in name: String) -> [Tab] { tabs.filter { $0.folder == name } }

    /// The person opened a tab: if a live folder showed it as new, the dot goes away.
    public mutating func markLiveTabSeen(_ id: Tab.ID) {
        guard let tab = tab(id), let name = tab.folder, folder(named: name)?.live?.isNew(tab) == true else { return }
        updateLiveFolder(name) { $0.markSeen(tab.url) }
    }
}
