import Foundation
import Testing
@testable import BrowserCore

@Suite struct CommandBarSearchTests {
    let gmail = Tab(url: URL(string: "https://mail.google.com/mail/u/0"), title: "Inbox (3) - Gmail", lastActiveAt: Date(timeIntervalSince1970: 10))
    let github = Tab(url: URL(string: "https://github.com/apple/swift"), title: "apple/swift: The Swift Programming Language", lastActiveAt: Date(timeIntervalSince1970: 20))
    let news = Tab(url: URL(string: "https://www.dailynews.example/world"), title: "Café Society - DAILY NEWS", lastActiveAt: Date(timeIntervalSince1970: 30))

    var tabs: [Tab] { [gmail, github, news] }

    @Test func emptyShowsRecentTabsFirst() {
        let ids = CommandBarSearch.suggestions(for: "", tabs: tabs).map(\.id)
        #expect(ids == [news, github, gmail].map { "tab:\($0.id.uuidString)" })
    }

    @Test func emptyExcludesCurrentTab() {
        let ids = CommandBarSearch.suggestions(for: " ", tabs: tabs, excluding: news.id).map(\.id)
        #expect(!ids.contains("tab:\(news.id.uuidString)"))
        #expect(ids.count == 2)
    }

    @Test func strongTabMatchComesFirst() {
        let results = CommandBarSearch.suggestions(for: "git", tabs: tabs)
        #expect(results.first?.id == "tab:\(github.id.uuidString)")
        #expect(results.contains(.search("git")))
    }

    @Test func weakMatchKeepsSearchFirst() {
        let results = CommandBarSearch.suggestions(for: "swift", tabs: tabs)
        #expect(results.first == .search("swift"))
        #expect(results.contains { $0.id == "tab:\(github.id.uuidString)" })
    }

    @Test func diacriticsAndCaseDoNotMatter() {
        let results = CommandBarSearch.suggestions(for: "CAFE", tabs: tabs)
        #expect(results.contains { $0.id == "tab:\(news.id.uuidString)" })
    }

    @Test func addressComesFirstAsOpen() {
        let results = CommandBarSearch.suggestions(for: "apple.com", tabs: tabs)
        #expect(results.first == .open(URL(string: "https://apple.com")!))
    }

    @Test func noMatchOnlySearch() {
        #expect(CommandBarSearch.suggestions(for: "zzzz", tabs: tabs) == [.search("zzzz")])
    }

    @Test func hostIgnoresWWW() {
        #expect(CommandBarSearch.score(news, query: "dailyn") == 120)
    }

    // On a page of webrtc-test.example, choices that only name the page (Allow Camera on
    // webrtc-test.example, Back to WebRTC Test) used to tie with the command's own title and fill
    // the four command lines before Allow WebRTC on This Site.
    @Test func ownTitleBeatsAChoiceThatNamesThePage() {
        let site = "webrtc-test.example"
        let page = Tab(url: URL(string: "https://\(site)/"), title: "WebRTC Test", lastActiveAt: Date(timeIntervalSince1970: 40))
        let commands = CommandCatalog(CommandCatalog.everyCommand).entries { descriptor -> [CommandChoice] in
            switch descriptor.id {
            case .permissionsSet:
                SitePermission.allCases.map { CommandChoice(.string($0.rawValue), title: "Allow \($0.rawValue) on \(site)", keywords: [$0.rawValue, site]) }
            case .pageGoToHistory:
                [CommandChoice(.integer(-1), title: "Back to WebRTC Test", keywords: [site])]
            default:
                []
            }
        }
        for query in ["webrtc", "WebRTC", "webrt"] {
            let found = CommandBarSearch.suggestions(for: query, tabs: [page], excluding: page.id, commands: commands)
                .compactMap { suggestion -> CommandID? in
                    if case .command(let entry) = suggestion { return entry.invocation.id }
                    return nil
                }
            #expect(found.first == .webRTCAllowForSite, "\(query): \(found)")
        }
        let allow = commands.first { $0.invocation.id == .webRTCAllowForSite }
        let camera = commands.first { $0.invocation.id == .permissionsSet }
        #expect(allow.flatMap { CommandBarSearch.score($0, query: "webrtc") } == 85)
        #expect(camera.flatMap { CommandBarSearch.score($0, query: "webrtc") } == 80)
    }

    // With no choices at all, nothing found only by scattered letters comes before it.
    @Test func webRTCComesFirstInTheBuiltInCatalog() {
        let commands = CommandCatalog(CommandCatalog.everyCommand).entries { _ in [] }
        let scored: [(CommandID, Int)] = commands.compactMap { entry in CommandBarSearch.score(entry, query: "webrtc").map { (entry.invocation.id, $0) } }
        let best = scored.max { $0.1 < $1.1 }
        #expect(best?.0 == .webRTCAllowForSite)
        #expect(scored.filter { $0.0 != .webRTCAllowForSite }.allSatisfy { $0.1 < 85 })
    }
}
