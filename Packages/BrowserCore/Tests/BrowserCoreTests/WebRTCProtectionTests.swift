import Foundation
import Testing
@testable import BrowserCore

@Suite struct WebRTCProtectionTests {
    @Test func settingsListTheAllowedSites() {
        #expect(WebRTCProtectionScript.settings(allowing: AdBlockSites()) == "var koruWebRTCProtection = {\"allowedSites\":[]};\n")
        let sites = AdBlockSites(allowed: ["www.meet.example", "calls.org", "https://calls.org/room"])
        #expect(WebRTCProtectionScript.settings(allowing: sites) == "var koruWebRTCProtection = {\"allowedSites\":[\"calls.org\",\"meet.example\"]};\n")
    }

    @Test func anAllowedSiteCoversItsSubdomains() {
        var sites = AdBlockSites()
        sites.setAllowed("example.com", true)
        #expect(sites.isAllowed("meet.example.com"))
        #expect(!sites.isAllowed("notexample.com"))
    }

    @Test func onlyPeopleChangeTheProtection() {
        let allow = CommandCatalog.builtIn.first { $0.id == .webRTCAllowForSite }
        #expect(allow?.availableToAgents == false)
        #expect(CommandCatalog.builtIn.contains { $0.id == .webRTCStatus })
    }
}
