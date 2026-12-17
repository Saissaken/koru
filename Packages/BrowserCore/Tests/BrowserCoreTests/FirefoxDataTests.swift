import Foundation
import Testing
@testable import BrowserCore

@Suite struct FirefoxDataTests {
    @Test func firefoxAndZenAreNotChromium() {
        for source in [ImportSource.firefox, .zen] {
            #expect(source.isFirefox && !source.isChromium)
            #expect(source.keychainService == nil && source.chromiumUserDataCandidates.isEmpty)
        }
        #expect(ImportSource(argument: "zen") == .zen)
        #expect(ImportSource(argument: "Firefox") == .firefox)
    }

    @Test func readsProfilesDefaultFirst() {
        let ini = """
        [General]
        StartWithLastProfile=1

        [Profile1]
        Name=Work
        IsRelative=1
        Path=Profiles/abc.work

        [Profile0]
        Name=default-release
        IsRelative=1
        Path=Profiles/xyz.default-release

        [Profile2]
        Name=Elsewhere
        IsRelative=0
        Path=/Volumes/Other/profile

        [Install4F96D1932A9F858E]
        Default=Profiles/xyz.default-release
        Locked=1
        """
        let profiles = FirefoxData.profiles(ini: ini, browserName: "Zen")
        #expect(profiles.map(\.folder) == ["Profiles/xyz.default-release", "Profiles/abc.work"])
        #expect(profiles.map(\.name) == ["Zen", "Work"])
        #expect(FirefoxData.profiles(ini: "", browserName: "Zen").isEmpty)
    }

    @Test func historyTimesAreMicroseconds() throws {
        let entry = try #require(FirefoxData.historyEntry(url: "https://example.com/", title: nil, visitCount: 0,
                                                          lastVisitDate: 1_700_000_000_000_000))
        #expect(entry.lastVisitedAt == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(entry.visitCount == 1)
        #expect(FirefoxData.historyEntry(url: "about:config", title: "", visitCount: 1, lastVisitDate: 0) == nil)
    }

    @Test func bookmarksKeepTheirFoldersAndSkipTags() {
        let rows = [
            FirefoxData.BookmarkRow(id: 1, parent: 0, title: "", url: nil),
            FirefoxData.BookmarkRow(id: 3, parent: 1, title: "toolbar", url: nil),
            FirefoxData.BookmarkRow(id: 4, parent: 1, title: "tags", url: nil),
            FirefoxData.BookmarkRow(id: 10, parent: 3, title: "Recipes", url: nil),
            FirefoxData.BookmarkRow(id: 11, parent: 10, title: "Bread", url: "https://bread.example/"),
            FirefoxData.BookmarkRow(id: 12, parent: 3, title: "News", url: "https://news.example/"),
            FirefoxData.BookmarkRow(id: 13, parent: 4, title: "tagged", url: "https://tagged.example/"),
            FirefoxData.BookmarkRow(id: 14, parent: 3, title: "Script", url: "javascript:void(0)"),
        ]
        let pages = FirefoxData.bookmarks(rows)
        #expect(pages.map(\.title) == ["Bread", "News"])
        #expect(pages.map(\.folder) == [["Bookmarks Toolbar", "Recipes"], ["Bookmarks Toolbar"]])
    }

    @Test func cookieExpiryInSecondsOrMilliseconds() {
        let seconds = FirefoxData.cookie(host: ".example.com", name: "a", value: "1", path: "/", expiry: 1_900_000_000,
                                         isSecure: true, isHTTPOnly: false, sameSite: 1)
        let millis = FirefoxData.cookie(host: ".example.com", name: "a", value: "1", path: "", expiry: 1_900_000_000_000,
                                        isSecure: false, isHTTPOnly: true, sameSite: 2)
        #expect(seconds.expires == Date(timeIntervalSince1970: 1_900_000_000))
        #expect(millis.expires == seconds.expires)
        #expect(seconds.sameSite == .lax && millis.sameSite == .strict)
        #expect(millis.path == "/")
        let session = FirefoxData.cookie(host: "x.example", name: "s", value: "v", path: "/", expiry: 1_900_000_000,
                                         isSecure: false, isHTTPOnly: false, sameSite: 0, isSession: true)
        #expect(session.expires == nil)
    }
}
