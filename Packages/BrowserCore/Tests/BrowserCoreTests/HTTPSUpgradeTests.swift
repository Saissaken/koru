import Foundation
import Testing
@testable import BrowserCore

@Suite struct HTTPSUpgradeTests {
    @Test func upgradesPlainHTTP() {
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://example.com/a?b=1#c")!)?.absoluteString == "https://example.com/a?b=1#c")
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://example.com:80/")!)?.absoluteString == "https://example.com/")
    }

    @Test func leavesOthersAlone() {
        #expect(HTTPSUpgrade.upgraded(URL(string: "https://example.com/")!) == nil)
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://example.com:8080/")!) == nil)
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://localhost/")!) == nil)
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://192.168.1.1/")!) == nil)
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://printer.local/")!) == nil)
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://router/")!) == nil)
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://[::1]/")!) == nil)
    }

    @Test func fallsBackForSitesThatFailed() {
        let url = URL(string: "http://old.example/")!
        #expect(HTTPSUpgrade.upgraded(url, skipping: ["old.example"]) == nil)
        #expect(HTTPSUpgrade.upgraded(url, skipping: ["other.example"]) != nil)
    }

    @Test func settingDefaultsOnAndSurvivesOldFiles() throws {
        #expect(BrowserSettings().upgradesToHTTPS)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(old.upgradesToHTTPS)
        let command = try #require(CommandCatalog.builtIn.first { $0.id == .settingsHTTPSUpgrade })
        #expect(command.availableToAgents == false)
    }
}
