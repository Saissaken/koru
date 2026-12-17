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

    @Test func skipsTheUnusedOldDefaultAndNamesFirefoxsOwnProfiles() {
        let ini = """
        [Profile1]
        Name=default
        IsRelative=1
        Path=Profiles/old.default
        Default=1

        [Profile0]
        Name=Default (release)
        IsRelative=1
        Path=Profiles/new.Default (release)

        [Profile2]
        Name=dev-edition-default
        IsRelative=1
        Path=Profiles/dev.dev-edition-default

        [Install6F193CCC56814779]
        Default=Profiles/new.Default (release)
        """
        let profiles = FirefoxData.profiles(ini: ini, browserName: "Zen")
        #expect(profiles.map(\.folder) == ["Profiles/new.Default (release)", "Profiles/dev.dev-edition-default"])
        #expect(profiles.map(\.name) == ["Zen", "Zen"])
    }

    @Test func bookmarksFollowTheTreeOrder() {
        let rows = [
            FirefoxData.BookmarkRow(id: 1, parent: 0, title: "", url: nil),
            FirefoxData.BookmarkRow(id: 3, parent: 1, title: "toolbar", url: nil, position: 1),
            FirefoxData.BookmarkRow(id: 20, parent: 3, title: "A", url: nil, position: 1),
            FirefoxData.BookmarkRow(id: 50, parent: 3, title: "B", url: nil, position: 0),
            FirefoxData.BookmarkRow(id: 21, parent: 20, title: "in A", url: "https://a.example/", position: 0),
            FirefoxData.BookmarkRow(id: 51, parent: 50, title: "in B", url: "https://b.example/", position: 0),
            FirefoxData.BookmarkRow(id: 60, parent: 3, title: "after", url: "https://c.example/", position: 2),
        ]
        #expect(FirefoxData.bookmarks(rows).map(\.title) == ["in B", "in A", "after"])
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
            FirefoxData.BookmarkRow(id: 12, parent: 3, title: "News", url: "https://news.example/", position: 1),
            FirefoxData.BookmarkRow(id: 13, parent: 4, title: "tagged", url: "https://tagged.example/"),
            FirefoxData.BookmarkRow(id: 14, parent: 3, title: "Script", url: "javascript:void(0)", position: 2),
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
        let session = FirefoxData.cookie(host: "x.example", name: "s", value: "v", path: "/", expiry: 0,
                                         isSecure: false, isHTTPOnly: false, sameSite: 0)
        #expect(session.expires == nil)
    }
}
