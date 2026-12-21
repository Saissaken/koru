import Foundation
import Testing
@testable import BrowserCore

@Suite struct CookieBannerTests {
    @Test func settingsListTheSkippedSites() {
        #expect(CookieBannerScript.settings(skipping: AdBlockSites()) == "var koruCookieBanners = {\"skippedSites\":[]};\n")
        let sites = AdBlockSites(allowed: ["www.b.com", "a.org", "https://a.org/x"])
        #expect(CookieBannerScript.settings(skipping: sites) == "var koruCookieBanners = {\"skippedSites\":[\"a.org\",\"b.com\"]};\n")
    }

    @Test func aRejectedBannerCountsOnce() {
        var activity = CookieBannerActivity()
        activity.record(.init(type: "popupFound", site: "www.example.com", cmp: "onetrust"))
        #expect(activity.latest(for: "example.com")?.outcome == .found)
        activity.record(.init(type: "optOutResult", site: "example.com", cmp: "onetrust", result: true))
        activity.record(.init(type: "autoconsentDone", site: "example.com", cmp: "onetrust", isCosmetic: false))
        #expect(activity.entries.count == 1)
        #expect(activity.latest(for: "example.com")?.outcome == .rejected)
        #expect(activity.handledCount == 1)
    }

    @Test func aHiddenBannerIsHiddenNotRejectedTwice() {
        var activity = CookieBannerActivity()
        activity.record(.init(type: "popupFound", site: "news.site.com", cmp: "generic"))
        activity.record(.init(type: "optOutResult", site: "news.site.com", cmp: "generic", result: true))
        activity.record(.init(type: "autoconsentDone", site: "news.site.com", cmp: "generic", isCosmetic: true))
        #expect(activity.latest(for: "site.com")?.outcome == .hidden)
        #expect(activity.handledCount == 1)
    }

    @Test func failuresAndErrors() {
        var activity = CookieBannerActivity()
        activity.record(.init(type: "optOutResult", site: "a.com", cmp: "x", result: false))
        #expect(activity.latest(for: "a.com")?.outcome == .failed)
        #expect(activity.handledCount == 0)

        activity.record(.init(type: "optOutResult", site: "b.com", cmp: "y", result: true))
        activity.record(.init(type: "autoconsentError", site: "b.com"))
        #expect(activity.latest(for: "b.com")?.outcome == .rejected, "an error after a rejection doesn't undo it")
    }

    @Test func ignoresOtherMessagesAndBadSites() {
        var activity = CookieBannerActivity()
        activity.record(.init(type: "report", site: "a.com"))
        activity.record(.init(type: "popupFound", site: "not a host", cmp: "x"))
        #expect(activity.entries.isEmpty)
        activity.record(.init(type: "popupFound", site: "127.0.0.1", cmp: "x"))
        #expect(activity.latest(for: "127.0.0.1") != nil)
    }

    @Test func keepsTheNewestEntries() {
        var activity = CookieBannerActivity()
        for index in 0..<(CookieBannerActivity.limit + 10) {
            activity.record(.init(type: "optOutResult", site: "site\(index).com", cmp: "x", result: true))
        }
        #expect(activity.entries.count == CookieBannerActivity.limit)
        #expect(activity.entries.first?.site == "site\(CookieBannerActivity.limit + 9).com")
        #expect(activity.handledCount == CookieBannerActivity.limit + 10)
    }

    @Test func reportsDecodeFromTheScript() throws {
        let json = #"{"type":"optOutResult","site":"example.com","cmp":"onetrust","result":true,"isCosmetic":null,"mainFrame":false}"#
        let report = try JSONDecoder().decode(CookieBannerReport.self, from: Data(json.utf8))
        #expect(report == .init(type: "optOutResult", site: "example.com", cmp: "onetrust", result: true, mainFrame: false))
    }
}

@Suite struct CookieBannerPageCountTests {
    @Test func countsEachHandledBannerOnce() {
        var page = CookieBannerPageCount()
        let found = page.record(.init(type: "popupFound", site: "a.com", cmp: "onetrust"))
        #expect(!found)
        let rejected = page.record(.init(type: "optOutResult", site: "a.com", cmp: "onetrust", result: true))
        #expect(rejected)
        let hiddenToo = page.record(.init(type: "autoconsentDone", site: "a.com", cmp: "onetrust", isCosmetic: true))
        #expect(!hiddenToo, "the same banner hidden after its rejection")
        let another = page.record(.init(type: "autoconsentDone", site: "a.com", cmp: "generic", isCosmetic: true))
        #expect(another)
        #expect(page.count == 2)
    }

    @Test func failuresAndClicksDontCount() {
        var page = CookieBannerPageCount()
        let failed = page.record(.init(type: "optOutResult", site: "a.com", cmp: "x", result: false))
        let clicked = page.record(.init(type: "autoconsentDone", site: "a.com", cmp: "x", isCosmetic: false))
        let error = page.record(.init(type: "autoconsentError", site: "a.com"))
        #expect(!failed && !clicked && !error)
        #expect(page == CookieBannerPageCount())
    }
}
