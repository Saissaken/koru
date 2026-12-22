import AdBlockRules
import BrowserCore
import Foundation

/// One flow of docs/PERFORMANCE.md that the core can time without a Mac.
struct CoreBenchmark {
    var name: String
    var iterations: Int
    var body: () -> Void

    func run() -> PerformanceMetric {
        PerformanceMetric(name: name, values: Stopwatch.milliseconds(iterations: iterations, warmup: 3, body))
    }
}

/// Names start with `core.` and match the flow names in docs/PERFORMANCE.md.
enum CoreBenchmarks {
    static var all: [CoreBenchmark] {
        commandBar + semantic + tabs + session + adBlock + commands + cookieBanners + assistant
    }

    // MARK: Fixtures

    /// A realistic mix of sites, so the command bar's matching does real work.
    static let hosts = [
        "github.com", "www.google.com", "news.ycombinator.com", "developer.apple.com", "en.wikipedia.org",
        "www.youtube.com", "mail.google.com", "docs.swift.org", "stackoverflow.com", "www.reddit.com",
        "www.nytimes.com", "open.spotify.com", "www.netflix.com", "claude.ai", "app.slack.com",
    ]

    static func tabs(_ count: Int) -> TabList {
        var list = TabList()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<count {
            let host = hosts[i % hosts.count]
            let tab = Tab(
                url: URL(string: "https://\(host)/path/\(i)?q=item\(i)"),
                title: "Page \(i) · \(host) — Résumé of issue #\(i * 7)",
                lastActiveAt: start.addingTimeInterval(Double(i))
            )
            _ = list.open(tab, at: start.addingTimeInterval(Double(i)))
        }
        return list
    }

    /// A fixed catalog of 100 commands, so adding a feature's commands doesn't read as a regression.
    /// The real catalog's size shows in the app benchmarks.
    static let catalog = CommandCatalog((0..<100).map { i in
        CommandDescriptor(
            CommandID(rawValue: "bench\(i / 10).command\(i)"),
            title: "Benchmark Command \(i) \(hosts[i % hosts.count])",
            summary: "A command used only to time the catalog.",
            keywords: ["bench", "group\(i / 10)", "item\(i)"],
            arguments: i.isMultiple(of: 3)
                ? [.init("id", summary: "An id."), .init("enabled", .boolean, required: false, summary: "On or off.")]
                : [.init("text", required: false, summary: "Some text.")]
        )
    })

    static let catalogEntries = catalog.entries { descriptor in
        (0..<5).map { CommandChoice(.string("choice\($0)"), title: "\(descriptor.title) option \($0)") }
    }

    // MARK: Command bar (⌘T): runs on every keystroke, so it has the tightest budget.

    static var commandBar: [CoreBenchmark] {
        let list = tabs(500)
        let phrase = "github pull request review"
        return [
            CoreBenchmark(name: "core.commandBar.open.500tabs", iterations: 50) {
                _ = CommandBarSearch.suggestions(for: "", tabs: list.tabs, excluding: list.selectedID, commands: catalogEntries)
            },
            CoreBenchmark(name: "core.commandBar.keystroke.500tabs.100commands", iterations: 10) {
                // One sample is a whole phrase typed a letter at a time; budgets are per phrase. Like the app,
                // the text is folded once when typing starts, then each keystroke reuses it.
                let index = CommandBarIndex(tabs: list.tabs, excluding: list.selectedID, commands: catalogEntries)
                for end in phrase.indices {
                    _ = CommandBarSearch.suggestions(for: String(phrase[...end]), in: index)
                }
            },
            CoreBenchmark(name: "core.commandBar.autofill.5000pages", iterations: 10) {
                // Built on the first key from a full history, then each keystroke of the phrase completes.
                let completion = AddressCompletion(history: historyPages, openPages: list.tabs.compactMap(\.url))
                for end in phrase.indices { _ = completion.completion(for: String(phrase[...end])) }
            },
            CoreBenchmark(name: "core.addressInput.resolve.1000", iterations: 30) {
                for i in 0..<1000 {
                    _ = AddressInput.resolve(i.isMultiple(of: 3) ? "how to write swift \(i)" : "\(hosts[i % hosts.count])/page/\(i)")
                }
            },
        ]
    }

    // MARK: Search by meaning: one query against a full history, then blending with ⌘T's lines.

    static var semantic: [CoreBenchmark] {
        let dimension = 512
        var index = SemanticIndex(modelID: "bench", dimension: dimension)
        var seed: UInt64 = 42
        func next() -> Float {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Float(Int64(bitPattern: seed >> 11) % 2000) / 1000 - 1
        }
        for i in 0..<BrowsingHistory.maxEntries {
            let vector = (0..<dimension).map { _ in next() }
            index.upsert(URL(string: "https://\(hosts[i % hosts.count])/page/\(i)")!, title: "Page \(i)", vector: vector, contentHash: UInt64(i))
        }
        let query = (0..<dimension).map { _ in next() }
        let list = tabs(500)
        let keyword = CommandBarSearch.suggestions(for: "github pull request review", tabs: list.tabs, commands: catalogEntries)
        let hits = index.search(query, limit: 20)
        return [
            CoreBenchmark(name: "core.semantic.search.5000", iterations: 20) { _ = index.search(query, limit: 20) },
            CoreBenchmark(name: "core.semantic.blend", iterations: 50) {
                let related = SemanticRanking.related(hits, indexSize: index.count, tabs: list.tabs)
                _ = SemanticRanking.merge(keyword, related: related)
            },
        ]
    }

    // MARK: Tabs

    static var tabs: [CoreBenchmark] {
        let list = tabs(500)
        let ids = list.tabs.map(\.id)
        let awake = Set(ids)
        let later = Date(timeIntervalSince1970: 1_800_100_000)
        var library = ProfileLibrary()
        for host in hosts.prefix(ProfileLibrary.maxFavorites) {
            if let url = URL(string: "https://\(host)/") { library.addFavorite(url: url, title: host) }
        }
        return [
            CoreBenchmark(name: "core.tabs.openClose.500", iterations: 20) {
                var fresh = TabList()
                var opened: [Tab.ID] = []
                for i in 0..<500 { opened.append(fresh.open(Tab(url: URL(string: "https://example.com/\(i)")))) }
                for id in opened { _ = fresh.close(id) }
            },
            CoreBenchmark(name: "core.tabs.switch.500tabs", iterations: 20) {
                var copy = list
                for id in ids.prefix(100) { copy.select(id, at: later) }
            },
            CoreBenchmark(name: "core.sidebar.favoriteMarks.500tabs", iterations: 50) {
                // What every sidebar render asks of each row: is this tab one of the favorites?
                let sites = library.favoriteSites
                _ = list.tabs.reduce(0) { $0 + (sites.contains($1.url) ? 1 : 0) }
            },
            CoreBenchmark(name: "core.hibernation.pick.500tabs", iterations: 50) {
                _ = Hibernation.tabsToHibernate(in: list, awake: awake, after: 15, now: later)
            },
            sidebarLayout(list),
        ]
    }

    /// What every sidebar render does before its rows: group the 500 tabs under their folders.
    /// 300 tabs sit in 20 folders of 15, every fourth one nested and one collapsed; 200 are at the top.
    static func sidebarLayout(_ base: TabList) -> CoreBenchmark {
        var list = base
        for (i, id) in list.tabs.map(\.id).prefix(300).enumerated() {
            let group = i / 15
            list.setFolder(of: id, to: group.isMultiple(of: 4) ? "Group \(group) / Inner" : "Group \(group)")
        }
        list.setFolder("Group 5", collapsed: true)
        let grouped = list
        return CoreBenchmark(name: "core.sidebar.layout.500tabs", iterations: 50) {
            _ = grouped.sidebarLayout(for: grouped.tabs)
        }
    }

    // MARK: Session: saved after changes and read at launch.

    static var session: [CoreBenchmark] {
        let list = tabs(500)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("koru-bench-\(UUID().uuidString)", isDirectory: true)
        // Same store as the app: compact JSON. The app encodes on the main thread and hands the bytes to
        // BackgroundFileWriter, so the benchmark times the encode. Timing the atomic write too measured
        // the runner's disk: one run took 8.5 ms (p95 17.5 ms) on code that takes 3.4 ms.
        let store = JSONFileStore<TabList>(url: directory.appendingPathComponent("Session.json"), prettyPrinted: false)
        try? store.save(list)
        return [
            CoreBenchmark(name: "core.session.save.500tabs", iterations: 20) { _ = try? store.encode(list) },
            CoreBenchmark(name: "core.session.load.500tabs", iterations: 20) { _ = store.load() },
            savingWithHistories(list, in: directory.appendingPathComponent("app", isDirectory: true)),
            loadingHistory(in: directory),
        ]
    }

    /// What the app does on the main thread about a second after a change: encode the tab list,
    /// read the history of the 20 pages that changed and hand the files to the background writer.
    /// Each of the 500 tabs has 64 KB of back/forward history.
    static func savingWithHistories(_ list: TabList, in directory: URL) -> CoreBenchmark {
        let writer = BackgroundFileWriter(label: "koru-bench")
        let sessionStore = JSONFileStore<TabList>(url: directory.appendingPathComponent("Session.json"), prettyPrinted: false)
        var journal = TabHistoryJournal(folder: TabHistoryFolder(profileDirectory: directory), writer: writer)
        let ids = list.tabs.map(\.id)
        let states = (0..<2).map { Data(repeating: UInt8($0), count: 64 * 1024) }
        for id in ids { journal.capture(states[0], for: id) }
        journal.save(keeping: Set(ids))
        writer.flush()
        var round = 0
        return CoreBenchmark(name: "core.session.save.500tabs.histories", iterations: 20) {
            round += 1
            if let data = try? sessionStore.encode(list) { writer.write(data, to: sessionStore.url) }
            for id in ids.prefix(20) { journal.capture(states[round % 2], for: id) }
            journal.save(keeping: Set(ids))
        }
    }

    /// A full history: 5,000 pages over the benchmark hosts.
    static let historyPages: [HistoryEntry] = {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        return (0..<BrowsingHistory.maxEntries).compactMap { i -> HistoryEntry? in
            let host = hosts[i % hosts.count]
            guard let url = URL(string: "https://\(host)/article/\(i)") else { return nil }
            return HistoryEntry(url: url, title: "Article \(i) · \(host)", lastVisitedAt: start.addingTimeInterval(Double(-i) * 60), visitCount: 1 + i % 4)
        }
    }()

    /// History.json with 5,000 pages, read when a profile opens.
    static func loadingHistory(in directory: URL) -> CoreBenchmark {
        let history = BrowsingHistory(entries: historyPages)
        let store = JSONFileStore<BrowsingHistory>(url: directory.appendingPathComponent("History.json"), prettyPrinted: false)
        try? store.save(history)
        return CoreBenchmark(name: "core.history.load.5000", iterations: 20) { _ = store.load() }
    }

    // MARK: Ad blocker: filter lists are converted after each download.

    static let filterList: String = {
        var lines = ["[Adblock Plus 2.0]", "! Title: Synthetic list for benchmarks"]
        for i in 0..<20_000 {
            switch i % 5 {
            case 0: lines.append("||ads\(i).example.com^")
            case 1: lines.append("||tracker\(i).net^$third-party")
            case 2: lines.append("##.ad-slot-\(i)")
            case 3: lines.append("site\(i).com##.banner-\(i)")
            default: lines.append("@@||cdn\(i).example.org^$script")
            }
        }
        return lines.joined(separator: "\n")
    }()

    static var adBlock: [CoreBenchmark] {
        let converted = FilterListConverter.convert(filterList)
        return [
            CoreBenchmark(name: "core.adblock.convert.20k", iterations: 5) { _ = FilterListConverter.convert(filterList) },
            CoreBenchmark(name: "core.adblock.encode.20k", iterations: 5) {
                _ = ContentBlockerJSON.lists(from: [converted], allowedSites: ["example.com", "news.ycombinator.com"])
            },
        ]
    }

    // MARK: Commands: every ⌘T line, MCP call and CLI call goes through these.

    static var commands: [CoreBenchmark] {
        let invocations = catalog.descriptors.filter { $0.arguments.allSatisfy { !$0.isRequired } }.map { CommandInvocation($0.id) }
        let server = MCPServer(catalog: catalog)
        let listTools = Data(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#.utf8)
        return [
            CoreBenchmark(name: "core.commands.validate.10000", iterations: 30) {
                for i in 0..<10_000 { _ = try? catalog.validate(invocations[i % invocations.count]) }
            },
            CoreBenchmark(name: "core.commands.entries.100", iterations: 50) {
                _ = catalog.entries { descriptor in [CommandChoice(.string("a"), title: descriptor.title)] }
            },
            CoreBenchmark(name: "core.mcp.toolsList.100", iterations: 50) { _ = server.receive(listTools) },
        ]
    }

    // MARK: Cookie banners

    /// The bundled Autoconsent rules, read from the checkout like the tests do.
    static let cookieBannerRulesData: Data? = try? Data(contentsOf: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("BrowserKit/Sources/CookieBanners/Resources/autoconsent-rules.json"))

    /// Every frame of every page asks for its rules; loading them happens once a launch.
    static var cookieBanners: [CoreBenchmark] {
        guard let data = cookieBannerRulesData, let rules = try? CookieBannerRules(data: data) else { return [] }
        let urls = hosts.map { "https://\($0)/some/page?id=1" }
        return [
            CoreBenchmark(name: "core.cookieBanners.rules.load", iterations: 10) { _ = try? CookieBannerRules(data: data) },
            CoreBenchmark(name: "core.cookieBanners.rules.mainFrame.15", iterations: 30) {
                for url in urls { _ = rules.json(url: url, mainFrame: true) }
            },
            CoreBenchmark(name: "core.cookieBanners.rules.frame.15", iterations: 30) {
                for url in urls { _ = rules.json(url: url, mainFrame: false) }
            },
        ]
    }

    // MARK: On-device AI: preparing a long page before the model reads it.

    /// About 100,000 characters in 400 paragraphs, the size of a long article.
    static let longPage: String = (0..<400).map { i in
        "Paragraph \(i) of a long article about \(hosts[i % hosts.count]). " +
            String(repeating: "It explains how the browser keeps pages fast, private and easy to read. ", count: 3)
    }.joined(separator: "\n\n")

    static var assistant: [CoreBenchmark] {
        [
            CoreBenchmark(name: "core.assistant.prepare.longPage", iterations: 10) {
                _ = PageChunker.chunks(of: longPage, maxTokens: AssistantLimits.summaryChunkTokens)
                _ = PassageRanker.relevant(longPage, to: "How does the browser keep pages private?")
            },
        ]
    }
}
