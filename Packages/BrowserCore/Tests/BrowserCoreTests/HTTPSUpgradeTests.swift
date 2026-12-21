import Foundation
import Testing
@testable import BrowserCore

@Suite struct HTTPSUpgradeTests {
    @Test func fallsBackOnlyWhenNoSecureConnectionIsPossible() {
        #expect(HTTPSUpgrade.fallsBack(afterErrorCode: -1004)) // cannot connect
        #expect(HTTPSUpgrade.fallsBack(afterErrorCode: -1200)) // TLS failed
        #expect(!HTTPSUpgrade.fallsBack(afterErrorCode: -1202)) // untrusted certificate
        #expect(!HTTPSUpgrade.fallsBack(afterErrorCode: -1201)) // expired certificate
        #expect(!HTTPSUpgrade.fallsBack(afterErrorCode: -999)) // cancelled
        #expect(!HTTPSUpgrade.fallsBack(afterErrorCode: -1003)) // no such host: HTTP fails too
    }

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

    @Test func asksBeforeLoadingOverHTTP() {
        let failure = PageFailure.httpsUnavailable
        #expect(failure.identifier == "httpsUnavailable")
        #expect(!failure.retriesWhenOnline)
        let actions = failure.actions(for: URL(string: "http://example.com/a"), canGoBack: true, hasCertificate: false)
        #expect(actions == [.goBack, .continueOverHTTP])
        #expect(ErrorPageAction.continueOverHTTP.identifier == "continueOverHTTP")
        #expect(ErrorPageAction.continueOverHTTP.invocation(searchEngine: .google)?.id == .siteContinueOverHTTP)
    }

    @Test func neverOffersHTTPForOtherAddresses() {
        let failure = PageFailure.httpsUnavailable
        #expect(failure.actions(for: URL(string: "https://example.com/"), canGoBack: false, hasCertificate: false).isEmpty)
        #expect(failure.actions(for: nil, canGoBack: false, hasCertificate: false).isEmpty)
        #expect(!PageFailure.cannotConnect.actions(for: URL(string: "http://example.com/"), canGoBack: false, hasCertificate: false)
            .contains(.continueOverHTTP))
    }

    /// FUZZ-11: Foundation on Linux rewrote a host made of 5,000 "(", so HTTPS first loaded another host.
    @Test func upgradingNeverChangesTheHost() {
        let text = "HTTP://" + String(repeating: "(", count: 5_000) + ".../%00"
        if let url = URL(string: text), let secure = HTTPSUpgrade.upgraded(url) {
            #expect(secure.host?.lowercased() == url.host?.lowercased())
        }
        #expect(HTTPSUpgrade.upgraded(URL(string: "http://example.com/a")!)?.absoluteString == "https://example.com/a")
    }
}
