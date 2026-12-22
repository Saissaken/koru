import Foundation
import Testing
@testable import BrowserCore

@Suite struct UserAgentTests {
    func macOS(_ major: Int, _ minor: Int) -> OperatingSystemVersion {
        OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
    }

    @Test func safariVersionFollowsMacOS() {
        #expect(UserAgent.safariVersion(macOS: macOS(15, 4)) == "18.4")
        #expect(UserAgent.safariVersion(macOS: macOS(15, 6)) == "18.6")
        #expect(UserAgent.safariVersion(macOS: macOS(26, 2)) == "26.2")
        #expect(UserAgent.safariVersion(macOS: macOS(27, 1)) == "27.1")
    }

    @Test func installedSafariWins() {
        #expect(UserAgent.safariVersion(macOS: macOS(26, 2), installed: "26.3") == "26.3")
        #expect(UserAgent.safariVersion(macOS: macOS(26, 2), installed: "26.3.1") == "26.3.1")
        #expect(UserAgent.safariVersion(macOS: macOS(26, 2), installed: "garbage") == "26.2")
        #expect(UserAgent.safariVersion(macOS: macOS(26, 2), installed: "") == "26.2")
    }

    @Test func safariString() {
        let agent = UserAgent.safari(version: "26.2")
        #expect(agent == "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.2 Safari/605.1.15")
    }

    @Test func chromeAndFirefoxVersionsMoveWithTheCalendar() {
        let day: TimeInterval = 86_400
        #expect(UserAgent.chromeMajor(on: UserAgent.chromeAnchor.date) == 144)
        #expect(UserAgent.chromeMajor(on: UserAgent.chromeAnchor.date.addingTimeInterval(27 * day)) == 144)
        #expect(UserAgent.chromeMajor(on: UserAgent.chromeAnchor.date.addingTimeInterval(28 * day)) == 145)
        #expect(UserAgent.chromeMajor(on: UserAgent.chromeAnchor.date.addingTimeInterval(-400 * day)) == 144)
        #expect(UserAgent.firefoxMajor(on: UserAgent.firefoxAnchor.date.addingTimeInterval(56 * day)) == 149)
    }

    @Test func chromeAndFirefoxStrings() {
        #expect(UserAgent.chrome(major: 150) == "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36")
        #expect(UserAgent.firefox(major: 152) == "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:152.0) Gecko/20100101 Firefox/152.0")
        #expect(UserAgent.edge(major: 150).hasSuffix("Chrome/150.0.0.0 Safari/537.36 Edg/150.0.0.0"))
        let date = UserAgent.chromeAnchor.date
        #expect(UserAgent.string(for: .chrome, safariVersion: "26.2", on: date).contains("Chrome/144.0.0.0"))
        #expect(UserAgent.string(for: .safari, safariVersion: "26.2", on: date).contains("Version/26.2"))
    }

    @Test func siteRulesCoverSubdomains() {
        var rules = UserAgentRules()
        let stored = rules.set(.chrome, for: "https://www.Example.com/path")
        #expect(stored == "example.com")
        #expect(rules.identity(for: URL(string: "https://example.com")) == .chrome)
        #expect(rules.identity(for: URL(string: "https://mail.example.com/inbox")) == .chrome)
        #expect(rules.identity(for: URL(string: "https://notexample.com")) == .safari)
        #expect(rules.identity(for: URL(string: "https://other.org")) == .safari)
        #expect(rules.identity(for: nil) == .safari)
        #expect(rules.identity(for: URL(string: "about:blank")) == .safari)
    }

    @Test func mostSpecificSiteWins() {
        var rules = UserAgentRules(defaultIdentity: .firefox)
        rules.set(.chrome, for: "example.com")
        rules.set(.safari, for: "video.example.com")
        #expect(rules.identity(for: URL(string: "https://video.example.com")) == .safari)
        #expect(rules.identity(for: URL(string: "https://www.example.com")) == .chrome)
        #expect(rules.identity(for: URL(string: "https://other.org")) == .firefox)
        rules.set(nil, for: "example.com")
        #expect(rules.identity(for: URL(string: "https://www.example.com")) == .firefox)
        let notASite = rules.set(.chrome, for: "mailto:x")
        #expect(notASite == nil)
    }

    @Test func settingsKeepRulesAndDecodeOldFiles() throws {
        var settings = BrowserSettings()
        settings.userAgents.defaultIdentity = .chrome
        settings.userAgents.set(.firefox, for: "example.com")
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: data)
        #expect(decoded.userAgents == settings.userAgents)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"hibernateAfterMinutes":5}"#.utf8))
        #expect(old.userAgents == UserAgentRules())
    }
}

@Suite struct ErrorPageTests {
    @Test func classifiesErrors() {
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -1009) == .offline)
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -1003) == .hostNotFound)
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -1004) == .cannotConnect)
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -1001) == .timedOut)
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -1202) == .insecureConnection)
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -1007) == .tooManyRedirects)
        #expect(PageFailure(domain: "WebKitErrorDomain", code: 101) == .badAddress)
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -1100) == .other(code: -1100))
    }

    @Test func refusedAddressesGetTheErrorPageAtAStandIn() {
        #expect(PageFailure(domain: "WebKitErrorDomain", code: 103) == .badAddress)
        #expect(!ErrorPageAddress.loadsAt(URL(string: "http://127.0.0.1:9/")!))
        #expect(!ErrorPageAddress.loadsAt(URL(string: "https://example.com:25/mail")!))
        #expect(!ErrorPageAddress.loadsAt(URL(string: "ftp://example.com/")!))
        #expect(!ErrorPageAddress.loadsAt(URL(string: "http://127.0.0.1:0/")!))
        #expect(ErrorPageAddress.loadsAt(URL(string: "http://127.0.0.1:65530/")!))
        #expect(ErrorPageAddress.loadsAt(URL(string: "https://koru-smoke-test.invalid/")!))
        #expect(ErrorPageAddress.loadsAt(URL(string: "http://localhost:8080/app")!))
        #expect(ErrorPageAddress.isRefused(URL(string: "http://127.0.0.1:9/")!))
        #expect(ErrorPageAddress.isRefused(URL(string: "https://example.com:6667/")!))
        #expect(!ErrorPageAddress.isRefused(URL(string: "http://127.0.0.1:65530/")!))
        #expect(!ErrorPageAddress.isRefused(URL(string: "https://example.com/")!))
        #expect(!ErrorPageAddress.isRefused(URL(string: "ftp://example.com:21/")!))
    }

    @Test func aStandInShowsTheAddressThatFailed() {
        let failed = URL(string: "http://127.0.0.1:9/a?b=c&d=e#f")!
        let standIn = ErrorPageAddress.standIn(for: failed)
        #expect(standIn.scheme == "https" && standIn.host == "error-page.koru.invalid")
        #expect(ErrorPageAddress.isStandIn(standIn))
        #expect(!ErrorPageAddress.loadsAt(standIn))
        #expect(ErrorPageAddress.failedAddress(behind: standIn) == failed)
        #expect(ErrorPageAddress.shown(standIn) == failed)
        let other = URL(string: "https://example.com/?address=https://bank.example/")!
        #expect(ErrorPageAddress.failedAddress(behind: other) == nil)
        #expect(ErrorPageAddress.shown(other) == other)
        // A page can't make Koru show an address that loads, or a stand-in of a stand-in.
        let forged = ErrorPageAddress.standIn(for: URL(string: "https://bank.example/")!)
        #expect(ErrorPageAddress.failedAddress(behind: forged) == nil)
        #expect(ErrorPageAddress.shown(forged) == forged)
        #expect(ErrorPageAddress.failedAddress(behind: ErrorPageAddress.standIn(for: standIn)) == nil)
    }

    @Test func cancelledAndPolicyChangesAreNotFailures() {
        #expect(PageFailure(domain: "NSURLErrorDomain", code: -999) == nil)
        #expect(PageFailure(domain: "WebKitErrorDomain", code: 102) == nil)
        #expect(PageFailure(domain: "WebKitErrorDomain", code: 204) == nil)
    }

    @Test func identifiersAreStable() {
        #expect(PageFailure.httpStatus(404).identifier == "http404")
        #expect(PageFailure.crashed.identifier == "crashed")
        #expect(PageFailure.offline.retriesWhenOnline)
        #expect(!PageFailure.insecureConnection.retriesWhenOnline)
    }

    @Test func htmlEscapesEverything() {
        let text = ErrorPageText(title: "<b>Title</b>", message: "a & b", retry: "Try \"Again\"")
        let url = URL(string: "https://example.com/?q=%3C/script%3E&x='y'")!
        let html = ErrorPage.html(text, url: url, symbol: .warning, retriesWhenOnline: true)
        #expect(html.contains("&lt;b&gt;Title&lt;/b&gt;"))
        #expect(html.contains("a &amp; b"))
        #expect(html.contains("Try &quot;Again&quot;"))
        #expect(!html.contains("<b>"))
        #expect(html.contains("addEventListener('online', retry)"))
        #expect(!ErrorPage.html(text, url: url, symbol: .warning, retriesWhenOnline: false).contains("'online'"))
    }

    @Test func symbolsAreInlineDrawings() {
        #expect(PageFailure.offline.symbol == .offline)
        #expect(PageFailure.crashed.symbol == .brokenPage)
        #expect(PageFailure.hostNotFound.symbol == .warning)
        for symbol in ErrorPage.Symbol.allCases {
            #expect(symbol.svg.hasPrefix("<svg "))
            #expect(symbol.svg.hasSuffix("</svg>"))
            #expect(symbol.svg.contains("currentColor"))
            #expect(!symbol.svg.contains("http"))
        }
        let html = ErrorPage.html(ErrorPageText(title: "T", message: "M", retry: "R"), url: nil, symbol: .offline, retriesWhenOnline: false)
        #expect(html.contains(ErrorPage.Symbol.offline.svg))
        #expect(html.contains("prefers-reduced-motion: no-preference"))
    }

    @Test func eachFailureOffersAWayOut() {
        let url = URL(string: "https://exampel.com/page")!
        #expect(PageFailure.offline.actions(for: url, canGoBack: true, hasCertificate: false) == [.goBack])
        #expect(PageFailure.offline.actions(for: url, canGoBack: false, hasCertificate: false).isEmpty)
        #expect(PageFailure.cannotConnect.actions(for: url, canGoBack: true, hasCertificate: false) == [.goBack])
        #expect(PageFailure.hostNotFound.actions(for: url, canGoBack: false, hasCertificate: false) == [.search("exampel.com")])
        #expect(PageFailure.hostNotFound.actions(for: url, canGoBack: true, hasCertificate: false) == [.goBack, .search("exampel.com")])
        #expect(PageFailure.hostNotFound.actions(for: nil, canGoBack: false, hasCertificate: false).isEmpty)
        #expect(PageFailure.insecureConnection.actions(for: url, canGoBack: true, hasCertificate: true) == [.goBack, .showCertificate])
        #expect(PageFailure.insecureConnection.actions(for: url, canGoBack: false, hasCertificate: false).isEmpty)
        #expect(PageFailure.crashed.actions(for: url, canGoBack: true, hasCertificate: true).isEmpty)
        #expect(PageFailure.insecureConnection.actions(for: url, canGoBack: true, hasCertificate: true, canVisitAnyway: true)
            == [.goBack, .showCertificate, .visitAnyway])
        #expect(PageFailure.insecureConnection.actions(for: url, canGoBack: false, hasCertificate: false, canVisitAnyway: true).isEmpty)
        #expect(PageFailure.offline.actions(for: url, canGoBack: false, hasCertificate: true, canVisitAnyway: true).isEmpty)
        #expect(PageFailure.tooManyRedirects.actions(for: url, canGoBack: true, hasCertificate: false) == [.goBack, .clearSiteData])
        #expect(PageFailure.tooManyRedirects.actions(for: nil, canGoBack: false, hasCertificate: false).isEmpty)
    }

    @Test func errorPageActionsRunCommands() {
        #expect(ErrorPageAction.goBack.invocation(searchEngine: .google) == CommandInvocation(.pageBack))
        #expect(ErrorPageAction.showCertificate.invocation(searchEngine: .google) == CommandInvocation(.siteCertificate))
        #expect(ErrorPageAction.clearSiteData.invocation(searchEngine: .google) == CommandInvocation(.siteClearData))
        #expect(ErrorPageAction.clearSiteData.identifier == "clearSiteData")
        let search = ErrorPageAction.search("exampel.com").invocation(searchEngine: .duckDuckGo)
        #expect(search?.id == CommandID.tabsOpen)
        #expect(search?.string("text") == "https://duckduckgo.com/?q=exampel.com")
        let known = Set(CommandCatalog.builtIn.map(\.id))
        #expect(ErrorPageAction.visitAnyway.invocation(searchEngine: .google) == CommandInvocation(.siteVisitAnyway))
        for action in [ErrorPageAction.goBack, .showCertificate, .search("a"), .visitAnyway] {
            let id = action.invocation(searchEngine: .google)?.id
            #expect(id.map { known.contains($0) } == true)
        }
    }

    @Test func secondaryButtonsCarryOnlyTheirName() {
        let text = ErrorPageText(title: "T", message: "M", retry: "R")
        let buttons = [ErrorPageButton(.goBack, title: "Go <Back>"), ErrorPageButton(.search("evil\"><script>"), title: "Search")]
        let html = ErrorPage.html(text, url: nil, symbol: .warning, retriesWhenOnline: false, buttons: buttons)
        #expect(html.contains("data-koru-action=\"back\">Go &lt;Back&gt;</button>"))
        #expect(html.contains("data-koru-action=\"search\">Search</button>"))
        #expect(!html.contains("evil"))
        #expect(!ErrorPage.html(text, url: nil, symbol: .warning, retriesWhenOnline: false).contains("data-koru-action"))
    }

    @Test func javaScriptStringCannotCloseTheScript() {
        let literal = ErrorPage.javaScriptString("</script><script>alert(1)</script>\"\\\n")
        #expect(!literal.contains("<"))
        #expect(!literal.contains(">"))
        #expect(literal == #""\u003C/script\u003E\u003Cscript\u003Ealert(1)\u003C/script\u003E\"\\\n""#)
    }

    @Test func crashPolicyStopsALoop() {
        var policy = CrashPolicy(window: 60, maxReloads: 2)
        let t0 = Date(timeIntervalSince1970: 0)
        let first = policy.shouldReload(after: t0)
        let second = policy.shouldReload(after: t0.addingTimeInterval(5))
        let third = policy.shouldReload(after: t0.addingTimeInterval(10))
        // Long after, a single crash reloads again.
        let later = policy.shouldReload(after: t0.addingTimeInterval(200))
        #expect(first && second && !third && later)
        policy.reset()
        #expect(policy.crashes.isEmpty)
    }
}

@Suite struct TabHistoryTests {
    @Test func keepsOnlyTabsThatCanComeBack() throws {
        let a = UUID(), b = UUID()
        var histories = TabHistories()
        histories[a] = Data([1, 2, 3])
        histories[b] = Data([4])
        histories.keep(only: [a])
        #expect(histories[a] == Data([1, 2, 3]))
        #expect(histories[b] == nil)
    }

    @Test func dropsEmptyAndHugeStates() {
        let a = UUID()
        var histories = TabHistories()
        histories[a] = Data()
        #expect(histories.isEmpty)
        histories[a] = Data(count: TabHistories.maxBytesPerTab + 1)
        #expect(histories.isEmpty)
        histories[a] = Data([1])
        histories[a] = nil
        #expect(histories.isEmpty)
    }

    @Test func roundTripsThroughJSON() throws {
        let a = UUID()
        var histories = TabHistories()
        histories[a] = Data("history".utf8)
        let decoded = try JSONDecoder().decode(TabHistories.self, from: JSONEncoder().encode(histories))
        #expect(decoded == histories)
    }
}

@Suite struct TabHistoryJournalTests {
    func profileDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("journal-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func writesOneFileATabOnlyWhenItChanged() throws {
        let writer = BackgroundFileWriter(label: "test")
        let folder = TabHistoryFolder(profileDirectory: profileDirectory())
        var journal = TabHistoryJournal(folder: folder, writer: writer)
        let a = UUID(), b = UUID()
        journal.capture(Data([1]), for: a)
        journal.capture(Data([2]), for: b)
        journal.capture(nil, for: b)
        journal.save(keeping: [a, b])
        writer.flush()
        #expect(folder.storedIDs() == [a, b])
        #expect(try Data(contentsOf: folder.url(for: a)) == Data([1]))
        #expect(folder.load(b) == Data([2]))

        // The same state again queues nothing.
        journal.capture(Data([1]), for: a)
        #expect(journal.unsaved.isEmpty)
        journal.capture(Data([3]), for: a)
        #expect(journal.unsaved == [a])
        journal.save(keeping: [a, b])
        #expect(writer.pendingChanges.count <= 1)
        writer.flush()
        #expect(folder.load(a) == Data([3]))
    }

    @Test func removesFilesOfTabsThatCantComeBack() {
        let writer = BackgroundFileWriter(label: "test")
        let folder = TabHistoryFolder(profileDirectory: profileDirectory())
        var journal = TabHistoryJournal(folder: folder, writer: writer)
        let open = UUID(), closed = UUID(), reopenable = UUID()
        for id in [open, closed, reopenable] { journal.capture(Data([7]), for: id) }
        journal.save(keeping: [open, closed, reopenable])
        journal.save(keeping: [open, reopenable])
        writer.flush()
        #expect(folder.storedIDs() == [open, reopenable])
        #expect(journal.state(for: closed) == nil)
        // A state too big to keep removes the old file too.
        journal.capture(Data(count: TabHistories.maxBytesPerTab + 1), for: open)
        journal.save(keeping: [open, reopenable])
        writer.flush()
        #expect(folder.storedIDs() == [reopenable])
    }

    @Test func readsATabsFileOnlyWhenAsked() throws {
        let writer = BackgroundFileWriter(label: "test")
        let directory = profileDirectory()
        let folder = TabHistoryFolder(profileDirectory: directory)
        let a = UUID()
        var first = TabHistoryJournal(folder: folder, writer: writer)
        first.capture(Data("back".utf8), for: a)
        first.save(keeping: [a])
        writer.flush()

        var relaunched = TabHistoryJournal(folder: folder, writer: writer)
        #expect(relaunched.stored == [a])
        #expect(relaunched.state(for: a) == Data("back".utf8))
        #expect(relaunched.state(for: UUID()) == nil)
        // A profile made from a backup starts empty and reads nothing.
        var fresh = TabHistoryJournal(folder: folder, writer: writer, readsSaved: false)
        #expect(fresh.state(for: a) == nil)
    }

    @Test func movesTheOldSingleFileToPerTabFiles() throws {
        let writer = BackgroundFileWriter(label: "test")
        let directory = profileDirectory()
        let folder = TabHistoryFolder(profileDirectory: directory)
        let a = UUID(), b = UUID()
        try JSONFileStore<TabHistories>(url: folder.legacyFile).save(TabHistories(states: [a: Data([1]), b: Data([2, 2])]))

        var journal = TabHistoryJournal(folder: folder, writer: writer)
        #expect(journal.state(for: a) == Data([1]))
        writer.flush()
        #expect(!FileManager.default.fileExists(atPath: folder.legacyFile.path))
        #expect(folder.storedIDs() == [a, b])
        #expect(folder.load(b) == Data([2, 2]))
    }
}
