import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteDataOnQuitTests {
    @Test func offByDefaultAndOldSettingsDecode() throws {
        #expect(!BrowserSettings().clearsSiteDataOnQuit)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"confirmsQuit":false}"#.utf8))
        #expect(!old.clearsSiteDataOnQuit)
        #expect(old.sitesKeptOnQuit.isEmpty)
    }

    @Test func keptSitesAreStoredNormalizedAndSorted() throws {
        var settings = BrowserSettings()
        let github = settings.keepSiteOnQuit("https://www.GitHub.com/login", keep: true)
        #expect(github == "github.com")
        let apple = settings.keepSiteOnQuit("apple.com", keep: true)
        #expect(apple == "apple.com")
        let again = settings.keepSiteOnQuit("github.com", keep: true)
        #expect(again == "github.com")
        #expect(settings.sitesKeptOnQuit == ["apple.com", "github.com"])
        #expect(settings.keepsSiteOnQuit("www.github.com"))
        let notASite = settings.keepSiteOnQuit("about:blank", keep: true)
        #expect(notASite == nil)
        settings.keepSiteOnQuit("apple.com", keep: false)
        #expect(settings.sitesKeptOnQuit == ["github.com"])
        settings.clearsSiteDataOnQuit = true
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.clearsSiteDataOnQuit)
        #expect(decoded.sitesKeptOnQuit == ["github.com"])
    }

    @Test func keepsRecordsOfKeptSitesOnly() {
        let kept = ["github.com", "mail.google.com"]
        #expect(SiteDataOnQuit.keeps(record: "github.com", sites: kept))
        // WebKit's record is the whole domain: keeping a subdomain keeps it.
        #expect(SiteDataOnQuit.keeps(record: "google.com", sites: kept))
        #expect(!SiteDataOnQuit.keeps(record: "example.com", sites: kept))
        #expect(!SiteDataOnQuit.keeps(record: "notgithub.com", sites: kept))
        #expect(!SiteDataOnQuit.keeps(record: "github.com", sites: []))
    }
}
