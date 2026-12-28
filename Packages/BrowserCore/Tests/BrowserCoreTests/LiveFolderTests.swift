import Foundation
import Testing
@testable import BrowserCore

@Suite struct FeedParserTests {
    @Test func readsRSS() throws {
        let xml = """
        <?xml version="1.0"?>
        <rss version="2.0"><channel>
          <title>Example Blog</title>
          <link>https://example.com/</link>
          <item><title>First post</title><link>https://example.com/first</link></item>
          <item><title><![CDATA[Second & more]]></title><link> /second </link></item>
          <item><title>No link</title><guid isPermaLink="true">https://example.com/third</guid></item>
          <item><title>Nowhere</title><guid>abc-123</guid></item>
          <item><title>Script</title><link>javascript:alert(1)</link></item>
        </channel></rss>
        """
        let feed = try FeedParser.parse(Data(xml.utf8), baseURL: URL(string: "https://example.com/feed.xml"))
        #expect(feed.title == "Example Blog")
        #expect(feed.items.map(\.title) == ["First post", "Second & more", "No link"])
        #expect(feed.items.map(\.url.absoluteString) == [
            "https://example.com/first", "https://example.com/second", "https://example.com/third",
        ])
    }

    @Test func readsAtom() throws {
        let xml = """
        <feed xmlns="http://www.w3.org/2005/Atom">
          <title>Release notes</title>
          <link href="https://example.org/"/>
          <entry>
            <title>Version 2</title>
            <link rel="replies" href="https://example.org/v2/comments"/>
            <link href="https://example.org/v2"/>
            <id>tag:example.org,2026:v2</id>
          </entry>
          <entry><title type="html">Version 1 &amp; fixes</title><link rel="alternate" href="/v1"/></entry>
        </feed>
        """
        let feed = try FeedParser.parse(Data(xml.utf8), baseURL: URL(string: "https://example.org/atom"))
        #expect(feed.title == "Release notes")
        #expect(feed.items.map(\.title) == ["Version 2", "Version 1 & fixes"])
        #expect(feed.items.map(\.url.absoluteString) == ["https://example.org/v2", "https://example.org/v1"])
    }

    @Test func readsRDF() throws {
        let xml = """
        <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns="http://purl.org/rss/1.0/">
          <channel><title>Old style</title></channel>
          <item><title>Entry</title><link>https://example.net/a</link></item>
        </rdf:RDF>
        """
        let feed = try FeedParser.parse(Data(xml.utf8))
        #expect(feed.title == "Old style")
        #expect(feed.items.map(\.title) == ["Entry"])
    }

    @Test func untitledEntryShowsItsHost() throws {
        let xml = "<rss><channel><item><link>https://example.com/x</link></item></channel></rss>"
        #expect(try FeedParser.parse(Data(xml.utf8)).items.first?.title == "example.com")
    }

    @Test func refusesWhatIsntAFeed() {
        #expect(throws: FeedParser.Failure.notAFeed) { try FeedParser.parse(Data("<html><body>Hi</body></html>".utf8)) }
        #expect(throws: FeedParser.Failure.notAFeed) { try FeedParser.parse(Data("not xml at all".utf8)) }
    }

    /// NAV4-2: a billion laughs. Ten entities of ten each would grow the title to a billion "lol"s.
    @Test func refusesEntityDeclarations() {
        var dtd = #"<!DOCTYPE rss [<!ENTITY lol0 "lol">"#
        for level in 1...9 { dtd += "<!ENTITY lol\(level) \"" + String(repeating: "&lol\(level - 1);", count: 10) + "\">" }
        dtd += "]>"
        let xml = dtd + "<rss><channel><title>&lol9;</title><item><link>https://example.com/x</link></item></channel></rss>"
        #expect(throws: FeedParser.Failure.notAFeed) { try FeedParser.parse(Data(xml.utf8)) }
        let utf16 = Data([0xff, 0xfe]) + Data(xml.utf16.flatMap { [UInt8($0 & 0xff), UInt8($0 >> 8)] })
        #expect(throws: FeedParser.Failure.notAFeed) { try FeedParser.parse(utf16) }
    }
}

@Suite struct LiveFolderSourceTests {
    @Test func readsGitHubLogins() {
        #expect(LiveFolderSource.githubLogin(" @octo-cat ") == "octo-cat")
        #expect(LiveFolderSource.githubLogin("octocat") == "octocat")
        #expect(LiveFolderSource.githubLogin("") == nil)
        #expect(LiveFolderSource.githubLogin("-octo") == nil)
        #expect(LiveFolderSource.githubLogin("octo--cat") == nil)
        #expect(LiveFolderSource.githubLogin("octo cat") == nil)
        #expect(LiveFolderSource.githubLogin("octo+is:pr") == nil)
        #expect(LiveFolderSource.githubLogin(String(repeating: "a", count: 40)) == nil)
    }

    @Test func readsFeedAddresses() {
        #expect(LiveFolderSource.feedURL("example.com/feed")?.absoluteString == "https://example.com/feed")
        #expect(LiveFolderSource.feedURL("http://example.com/rss")?.absoluteString == "http://example.com/rss")
        #expect(LiveFolderSource.feedURL("file:///etc/passwd") == nil)
        #expect(LiveFolderSource.feedURL("not a feed") == nil)
        #expect(LiveFolderSource.feedURL(nil) == nil)
    }

    @Test func readsGitHubQueries() {
        #expect(LiveFolderSource.GitHubQuery(typed: "PRs") == .pullRequests)
        #expect(LiveFolderSource.GitHubQuery(typed: "reviews") == .reviewRequests)
        #expect(LiveFolderSource.GitHubQuery(typed: "issues") == .issues)
        #expect(LiveFolderSource.GitHubQuery(typed: "stars") == nil)
    }

    @Test func asksGitHubSearch() throws {
        let url = LiveFolderSource.github(login: "octocat", query: .reviewRequests).requestURL
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.host == "api.github.com")
        #expect(components.path == "/search/issues")
        let query = components.queryItems?.first { $0.name == "q" }?.value
        #expect(query == "is:pr is:open archived:false review-requested:octocat")
        #expect(LiveFolderSource.github(login: "octocat", query: .issues).folderName == "Issues")
        #expect(LiveFolderSource.feed(URL(string: "https://www.example.com/rss")!).folderName == "example.com")
    }

    @Test func readsGitHubSearchResults() throws {
        let json = """
        {"total_count": 2, "incomplete_results": false, "items": [
          {"html_url": "https://github.com/acme/app/pull/12", "title": "Fix the crash", "number": 12},
          {"html_url": "https://github.com/acme/app/issues/7", "title": " Slow start ", "number": 7}
        ]}
        """
        let items = try LiveFolderSource.github(login: "octocat", query: .pullRequests).items(from: Data(json.utf8))
        #expect(items.map(\.title) == ["Fix the crash", "Slow start"])
        #expect(items.first?.url.absoluteString == "https://github.com/acme/app/pull/12")
        #expect(throws: (any Error).self) { try GitHubSearchResult.items(from: Data("{\"message\": \"rate limit\"}".utf8)) }
    }
}

@Suite struct LiveFolderUpdateTests {
    private func item(_ name: String) -> LiveItem { LiveItem(url: URL(string: "https://example.com/\(name)")!, title: name) }
    private func tab(_ name: String) -> Tab { Tab(url: URL(string: "https://example.com/\(name)")!, title: name, folder: "Feed") }
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func firstCheckOpensEverythingWithoutDots() {
        var folder = LiveFolder(source: .feed(URL(string: "https://example.com/rss")!))
        #expect(folder.isDue(at: start))
        let changes = folder.update(with: [item("a"), item("b"), item("a")], tabs: [], at: start)
        #expect(changes.open == [item("a"), item("b")])
        #expect(changes.close.isEmpty)
        #expect(folder.unseen.isEmpty)
        #expect(folder.itemIDs == [item("a").id, item("b").id])
        #expect(!folder.isDue(at: start.addingTimeInterval(29 * 60)))
        #expect(folder.isDue(at: start.addingTimeInterval(30 * 60)))
    }

    @Test func laterChecksDotNewItemsAndCloseGoneOnes() {
        var folder = LiveFolder(source: .feed(URL(string: "https://example.com/rss")!))
        _ = folder.update(with: [item("a"), item("b")], tabs: [], at: start)
        let a = tab("a"), b = tab("b"), mine = tab("mine")
        let changes = folder.update(with: [item("c"), item("a")], tabs: [a, b, mine], at: start.addingTimeInterval(1800))
        #expect(changes.open == [item("c")])
        #expect(changes.close == [b.id])
        #expect(folder.unseen == [item("c").id])
        #expect(folder.isNew(Tab(url: item("c").url)))
        #expect(!folder.isNew(a))
        folder.markSeen(item("c").url)
        #expect(folder.unseen.isEmpty)
    }

    @Test func closedTabsStayClosedAndDotsLeaveWithTheirItem() {
        var folder = LiveFolder(source: .feed(URL(string: "https://example.com/rss")!))
        _ = folder.update(with: [item("a")], tabs: [], at: start)
        _ = folder.update(with: [item("a"), item("b")], tabs: [tab("a")], at: start.addingTimeInterval(1800))
        #expect(folder.unseen == [item("b").id])
        // The person closed "a"; it doesn't come back. "b" left the feed, so its dot goes too.
        let changes = folder.update(with: [item("a")], tabs: [], at: start.addingTimeInterval(3600))
        #expect(changes.isEmpty)
        #expect(folder.unseen.isEmpty)
    }

    @Test func pinnedTabsAreNeverClosed() {
        var folder = LiveFolder(source: .feed(URL(string: "https://example.com/rss")!))
        _ = folder.update(with: [item("a")], tabs: [], at: start)
        var pinned = tab("a")
        pinned.pinnedURL = pinned.url
        let changes = folder.update(with: [], tabs: [pinned], at: start.addingTimeInterval(1800))
        #expect(changes.close.isEmpty)
    }

    @Test func keepsAtMostTheNewestItems() {
        var folder = LiveFolder(source: .feed(URL(string: "https://example.com/rss")!))
        let many = (0..<40).map { item("\($0)") }
        let changes = folder.update(with: many, tabs: [], at: start)
        #expect(changes.open.count == LiveFolder.maxItems)
    }

    @Test func failuresWaitLonger() {
        var folder = LiveFolder(source: .feed(URL(string: "https://example.com/rss")!))
        folder.failed(at: start)
        folder.failed(at: start)
        #expect(!folder.isDue(at: start.addingTimeInterval(119 * 60)))
        #expect(folder.isDue(at: start.addingTimeInterval(120 * 60)))
    }

    @Test func savesAndLoads() throws {
        var folder = LiveFolder(source: .github(login: "octocat", query: .issues))
        _ = folder.update(with: [item("a")], tabs: [], at: start)
        let data = try JSONEncoder().encode(folder)
        #expect(try JSONDecoder().decode(LiveFolder.self, from: data) == folder)
    }
}

@Suite struct LiveFolderTabListTests {
    private let source = LiveFolderSource.github(login: "octocat", query: .pullRequests)

    @Test func createsNamedLiveFolders() {
        var list = TabList()
        let first = list.createLiveFolder(source: source)
        let second = list.createLiveFolder(source: source)
        let named = list.createLiveFolder(named: "Mine", source: source)
        #expect([first, second, named] == ["Pull Requests", "Pull Requests 2", "Mine"])
        list.createFolder(named: "Plain")
        #expect(list.liveFolders.map(\.name) == ["Pull Requests", "Pull Requests 2", "Mine"])
        #expect(list.folder(named: "Mine")?.live?.source == source)
        let changedPlain = list.updateLiveFolder("Plain") { $0.failures = 1 }
        #expect(!changedPlain)
    }

    @Test func dotsLeaveWhenTheTabIsOpened() {
        var list = TabList()
        let name = list.createLiveFolder(source: source)
        let url = URL(string: "https://github.com/acme/app/pull/1")!
        list.updateLiveFolder(name) { $0.unseen = [url.absoluteString] }
        let id = list.open(Tab(url: url, folder: name), selecting: false)
        list.open(Tab(url: URL(string: "https://example.com")!))
        #expect(list.tabsFiled(in: name).map(\.id) == [id])
        #expect(list.folder(named: name)?.live?.isNew(list.tab(id)!) == true)
        list.markLiveTabSeen(id)
        #expect(list.folder(named: name)?.live?.unseen.isEmpty == true)
    }

    @Test func renamingOrNestingKeepsTheSource() throws {
        var list = TabList()
        let name = list.createLiveFolder(source: source)
        list.renameFolder(name, to: "Work PRs")
        #expect(list.folder(named: "Work PRs")?.live?.source == source)
        list.createFolder(named: "Work")
        let nested = list.moveFolder("Work PRs", into: "Work")
        #expect(nested == "Work / Work PRs")
        list.deleteFolder("Work")
        #expect(list.folder(named: "Work PRs")?.live?.source == source)
        let saved = try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(list))
        #expect(saved.liveFolders.map(\.name) == ["Work PRs"])
    }
}
