import Foundation
import Testing
@testable import BrowserCore

@Suite struct SharedSignInsTests {
    let personal = UUID()
    let work = UUID()

    @Test func nothingIsSharedByDefault() throws {
        let shared = SharedSignIns()
        #expect(shared.isEmpty)
        #expect(shared.sourceProfile(forCookieDomain: ".github.com") == nil)
        #expect(try JSONDecoder().decode(SharedSignIns.self, from: Data("{}".utf8)).isEmpty)
    }

    @Test func storesTypedSitesNormalized() {
        var shared = SharedSignIns()
        #expect(shared.share("https://www.GitHub.com/login?return=1", from: personal) == "github.com")
        #expect(shared.share(" Mail.Google.com ", from: personal) == "mail.google.com")
        #expect(shared.share("about:blank", from: personal) == nil)
        #expect(shared.share("not a site", from: personal) == nil)
        #expect(shared.share("com", from: personal) == nil)
        #expect(shared.share("localhost", from: personal) == nil)
        #expect(shared.sites.map(\.site) == ["github.com", "mail.google.com"])
    }

    @Test func oneEntryPerSiteSortedBySite() {
        var shared = SharedSignIns()
        shared.share("slack.com", from: work)
        shared.share("github.com", from: personal)
        shared.share("github.com", from: work)
        #expect(shared.sites == [SharedSignIn(site: "github.com", profileID: work), SharedSignIn(site: "slack.com", profileID: work)])
        #expect(shared.entry(forSite: "WWW.github.com")?.profileID == work)
    }

    @Test func cookieDomainsMatchTheSiteAndItsSubdomainsOnly() {
        #expect(SharedSignIns.cookieDomain("github.com", isCoveredBy: "github.com"))
        #expect(SharedSignIns.cookieDomain(".github.com", isCoveredBy: "github.com"))
        #expect(SharedSignIns.cookieDomain("API.GitHub.com", isCoveredBy: "github.com"))
        #expect(SharedSignIns.cookieDomain("www.github.com.", isCoveredBy: "github.com"))
        #expect(!SharedSignIns.cookieDomain("notgithub.com", isCoveredBy: "github.com"))
        #expect(!SharedSignIns.cookieDomain("github.com.evil.com", isCoveredBy: "github.com"))
        #expect(!SharedSignIns.cookieDomain(".com", isCoveredBy: "github.com"))
        #expect(!SharedSignIns.cookieDomain(".google.com", isCoveredBy: "mail.google.com"))
        #expect(!SharedSignIns.cookieDomain("", isCoveredBy: "github.com"))
        #expect(!SharedSignIns.cookieDomain(".", isCoveredBy: "github.com"))
    }

    @Test func theMostSpecificSiteNamesTheSourceProfile() {
        var shared = SharedSignIns()
        shared.share("google.com", from: personal)
        shared.share("mail.google.com", from: work)
        #expect(shared.sourceProfile(forCookieDomain: ".mail.google.com") == work)
        #expect(shared.sourceProfile(forCookieDomain: "inbox.mail.google.com") == work)
        #expect(shared.sourceProfile(forCookieDomain: ".google.com") == personal)
        #expect(shared.sourceProfile(forCookieDomain: "docs.google.com") == personal)
        #expect(shared.sourceProfile(forCookieDomain: ".youtube.com") == nil)
        #expect(shared.sourceProfiles(excluding: work) == [personal])
        #expect(shared.sourceProfiles(excluding: nil) == [personal, work])
    }

    @Test func unsharesBySiteAndByProfile() {
        var shared = SharedSignIns()
        shared.share("github.com", from: personal)
        shared.share("slack.com", from: work)
        shared.share("linear.app", from: work)
        #expect(shared.unshare("https://www.github.com/x")?.site == "github.com")
        #expect(shared.unshare("github.com") == nil)
        #expect(shared.sourceProfile(forCookieDomain: ".github.com") == nil)
        shared.removeSites(from: work)
        #expect(shared.isEmpty)
    }

    @Test func roundTripsAndToleratesBadFiles() throws {
        var shared = SharedSignIns()
        shared.share("github.com", from: personal)
        let decoded = try JSONDecoder().decode(SharedSignIns.self, from: JSONEncoder().encode(shared))
        #expect(decoded == shared)
        let messy = #"{"sites":[{"site":"WWW.Slack.com","profileID":"\#(work.uuidString)"},{"site":"com","profileID":"\#(work.uuidString)"},{"site":"::","profileID":"\#(work.uuidString)"}]}"#
        #expect(try JSONDecoder().decode(SharedSignIns.self, from: Data(messy.utf8)).sites.map(\.site) == ["slack.com"])
    }

    @Test func onlyTheUserCanShareOrUnshare() throws {
        let catalog = CommandCatalog()
        #expect(catalog.descriptor(.agentsShareSignIn)?.availableToAgents == false)
        #expect(catalog.descriptor(.agentsUnshareSignIn)?.availableToAgents == false)
        #expect(catalog.descriptor(.agentsSharedSignIns)?.availableToAgents == true)
        #expect(catalog.descriptor(.agentsSharedSignIns)?.showsInCommandBar == false)
        #expect(catalog.descriptor(.agentsSyncSignIns)?.availableToAgents == true)
        // No required argument: ⌘T runs them on the current site.
        #expect(catalog.descriptor(.agentsShareSignIn)?.choiceArgument == nil)
        #expect(try catalog.validate(CommandInvocation(.agentsShareSignIn, ["site": .string("github.com")])).id == .agentsShareSignIn)
    }
}
