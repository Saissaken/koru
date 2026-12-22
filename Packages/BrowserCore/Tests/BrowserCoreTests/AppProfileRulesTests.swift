import Foundation
import Testing
@testable import BrowserCore

@Suite struct AppProfileRulesTests {
    let work = UUID(), personal = UUID(), gone = UUID()
    let page = URL(string: "https://docs.example.com/a")!

    @Test func linksFromAnAppOpenInItsProfile() {
        var rules = SiteProfileRules()
        let stored = rules.setApp("Com.Tinyspeck.SlackMacGap", name: " Slack ", to: work)
        #expect(stored?.bundleID == "com.tinyspeck.slackmacgap" && stored?.name == "Slack")
        let existing: Set = [work, personal]
        #expect(rules.profile(for: page, fromApp: "com.tinyspeck.slackmacgap", current: personal, existing: existing) == work)
        #expect(rules.profile(for: page, fromApp: "com.tinyspeck.slackmacgap", current: work, existing: existing) == nil)
        #expect(rules.profile(for: page, fromApp: "com.apple.mail", current: personal, existing: existing) == nil)
        #expect(rules.profile(for: page, current: personal, existing: existing) == nil)
    }

    @Test func aSiteRuleWinsOverTheAppRule() {
        var rules = SiteProfileRules()
        rules.setApp("com.tinyspeck.slackmacgap", name: "Slack", to: work)
        rules.set("example.com", to: personal)
        let existing: Set = [work, personal]
        #expect(rules.profile(for: page, fromApp: "com.tinyspeck.slackmacgap", current: work, existing: existing) == personal)
        // A site rule to a deleted profile doesn't hide the app's rule.
        rules.set("example.com", to: gone)
        #expect(rules.profile(for: page, fromApp: "com.tinyspeck.slackmacgap", current: personal, existing: existing) == work)
    }

    @Test func findByNameRemoveAndForgetDeletedProfiles() {
        var rules = SiteProfileRules()
        rules.setApp("net.whatsapp.WhatsApp", name: "WhatsApp", to: personal)
        rules.setApp("com.tinyspeck.slackmacgap", name: "Slack", to: work)
        #expect(rules.apps.map(\.name) == ["Slack", "WhatsApp"])
        #expect(rules.appRule(for: "whatsapp")?.bundleID == "net.whatsapp.whatsapp")
        #expect(rules.setApp("not a bundle", name: "X", to: work) == nil)
        #expect(rules.removeApp("SLACK")?.name == "Slack")
        #expect(rules.removeApp("Slack") == nil)
        rules.removeRules(for: personal)
        #expect(rules.apps.isEmpty)
    }

    @Test func appRulesAreSavedAndOldFilesStillLoad() throws {
        var rules = SiteProfileRules()
        rules.set("example.com", to: work)
        rules.setApp("com.tinyspeck.slackmacgap", name: "Slack", to: work)
        let data = try JSONEncoder().encode(rules)
        #expect(try JSONDecoder().decode(SiteProfileRules.self, from: data) == rules)
        let old = try JSONDecoder().decode(SiteProfileRules.self, from: Data(#"{"rules":[]}"#.utf8))
        #expect(old.apps.isEmpty)
        #expect(!String(decoding: try JSONEncoder().encode(SiteProfileRules()), as: UTF8.self).contains("apps"))
    }
}
