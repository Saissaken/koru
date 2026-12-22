import Foundation
import Testing
@testable import BrowserCore

@Suite struct WebRTCProtectionTests {
    @Test func settingsListTheAllowedSites() {
        #expect(WebRTCProtectionScript.settings(allowing: AdBlockSites()) == "var koruWebRTCProtection = {\"allowedSites\":[]};\n")
        let sites = AdBlockSites(allowed: ["www.meet.example", "calls.org", "https://calls.org/room"])
        #expect(WebRTCProtectionScript.settings(allowing: sites) == "var koruWebRTCProtection = {\"allowedSites\":[\"calls.org\",\"meet.example\"]};\n")
    }

    /// WEB3-1: the handler's name is set per launch, as a string literal, never pasted as code.
    @Test func theHandlerNameIsAStringLiteral() {
        #expect(WebRTCProtectionScript.handler(named: "aB3") == "const koruWebRTCHandler = \"aB3\";\n")
        #expect(WebRTCProtectionScript.handler(named: "x\"y") == "const koruWebRTCHandler = \"x\\\"y\";\n")
        #expect(PageScriptName.retiredNames.contains("koruWebRTC"))
    }

    @Test func anAllowedSiteCoversItsSubdomains() {
        var sites = AdBlockSites()
        sites.setAllowed("example.com", true)
        #expect(sites.isAllowed("meet.example.com"))
        #expect(!sites.isAllowed("notexample.com"))
    }

    @Test func onlyPeopleChangeTheProtection() {
        let allow = CommandCatalog.everyCommand.first { $0.id == .webRTCAllowForSite }
        #expect(allow?.availableToAgents == false)
        #expect(CommandCatalog.everyCommand.contains { $0.id == .webRTCStatus })
    }
}
