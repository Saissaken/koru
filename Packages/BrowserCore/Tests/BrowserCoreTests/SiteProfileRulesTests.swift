import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteProfileRulesTests {
    let work = UUID()
    let personal = UUID()
    var existing: Set<UUID> { [work, personal] }

    func url(_ text: String) -> URL { URL(string: text)! }

    @Test func storesTypedSitesNormalized() {
        var rules = SiteProfileRules()
        #expect(rules.set("https://www.GitHub.com/org/repo", to: work) == "github.com")
        #expect(rules.set("about:blank", to: work) == nil)
        #expect(rules.set("not a site", to: work) == nil)
        #expect(rules.rules == [SiteProfileRule(site: "github.com", profileID: work)])
    }

    @Test func oneRulePerSiteSortedBySite() {
        var rules = SiteProfileRules()
        rules.set("slack.com", to: work)
        rules.set("github.com", to: work)
        rules.set("github.com", to: personal)
        #expect(rules.rules.map(\.site) == ["github.com", "slack.com"])
        #expect(rules.rule(forSite: "GitHub.com")?.profileID == personal)
    }

    @Test func matchesSubdomainsAndTheMostSpecificSite() {
        var rules = SiteProfileRules()
        rules.set("google.com", to: personal)
        rules.set("mail.google.com", to: work)
        #expect(rules.rule(for: url("https://mail.google.com/u/0"))?.profileID == work)
        #expect(rules.rule(for: url("https://docs.google.com/"))?.profileID == personal)
        #expect(rules.rule(for: url("https://www.google.com/search?q=x"))?.profileID == personal)
        #expect(rules.rule(for: url("https://notgoogle.com/")) == nil)
        #expect(rules.rule(for: url("file:///tmp/google.com")) == nil)
    }

    @Test func profileOnlyWhenItIsAnotherExistingOne() {
        var rules = SiteProfileRules()
        rules.set("github.com", to: work)
        rules.set("gone.com", to: UUID())
        #expect(rules.profile(for: url("https://github.com/"), current: personal, existing: existing) == work)
        #expect(rules.profile(for: url("https://github.com/"), current: work, existing: existing) == nil)
        #expect(rules.profile(for: url("https://gone.com/"), current: personal, existing: existing) == nil)
        #expect(rules.profile(for: url("https://example.com/"), current: personal, existing: existing) == nil)
    }

    @Test func removesBySiteAndByProfile() {
        var rules = SiteProfileRules()
        rules.set("github.com", to: work)
        rules.set("slack.com", to: work)
        rules.set("youtube.com", to: personal)
        #expect(rules.remove("https://www.github.com/x")?.site == "github.com")
        #expect(rules.remove("github.com") == nil)
        rules.removeRules(for: work)
        #expect(rules.rules.map(\.site) == ["youtube.com"])
    }

    @Test func roundTripsAndToleratesBadFiles() throws {
        var rules = SiteProfileRules()
        rules.set("github.com", to: work)
        let decoded = try JSONDecoder().decode(SiteProfileRules.self, from: JSONEncoder().encode(rules))
        #expect(decoded == rules)
        let messy = #"{"rules":[{"site":"WWW.Slack.com","profileID":"\#(work.uuidString)"},{"site":"::","profileID":"\#(work.uuidString)"}]}"#
        #expect(try JSONDecoder().decode(SiteProfileRules.self, from: Data(messy.utf8)).rules.map(\.site) == ["slack.com"])
        #expect(try JSONDecoder().decode(SiteProfileRules.self, from: Data("{}".utf8)).rules.isEmpty)
    }

    @Test func commandsAreDeclared() {
        let catalog = CommandCatalog()
        #expect(catalog.descriptor(.sitesSetProfile)?.choiceArgument?.name == "profile")
        #expect(catalog.descriptor(.sitesClearProfile) != nil)
        #expect(catalog.descriptor(.sitesList)?.availableToAgents == true)
        #expect(catalog.descriptor(.sitesList)?.showsInCommandBar == false)
    }
}
