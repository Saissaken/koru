import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteSecurityTests {
    func evaluate(_ address: String?, secureContent: Bool = true, problem: CertificateProblem? = nil) -> ConnectionSecurity {
        ConnectionSecurity.evaluate(url: address.flatMap(URL.init(string:)), hasOnlySecureContent: secureContent, certificateProblem: problem)
    }

    @Test func httpsIsSecure() {
        #expect(evaluate("https://example.com/") == .secure)
        #expect(evaluate("HTTPS://example.com/") == .secure)
    }

    @Test func httpsWithInsecurePartsIsMixed() {
        #expect(evaluate("https://example.com/", secureContent: false) == .mixedContent)
    }

    @Test func plainHTTPWarnsExceptOnThisMac() {
        #expect(evaluate("http://example.com/") == .notSecure)
        #expect(evaluate("http://localhost:3000/") == .local)
        #expect(evaluate("http://127.0.0.1/") == .local)
        #expect(evaluate("http://printer.local/") == .local)
        #expect(evaluate("http://[::1]:8080/") == .local)
    }

    @Test func localPages() {
        #expect(evaluate("file:///Users/me/page.html") == .local)
        #expect(evaluate("about:blank") == .writtenByPage)
        #expect(evaluate(nil) == .noPage)
    }

    @Test func certificateProblemWinsOverScheme() {
        #expect(evaluate("https://expired.badssl.com/", problem: .expired) == .certificateError)
    }

    @Test func warnings() {
        #expect(ConnectionSecurity.notSecure.isWarning)
        #expect(ConnectionSecurity.certificateError.isWarning)
        #expect(ConnectionSecurity.mixedContent.isWarning)
        #expect(!ConnectionSecurity.secure.isWarning)
        #expect(!ConnectionSecurity.local.isWarning)
    }

    @Test func certificateProblemsFromErrors() {
        #expect(CertificateProblem(errorDomain: "NSURLErrorDomain", code: -1201) == .expired)
        #expect(CertificateProblem(errorDomain: "NSURLErrorDomain", code: -1202) == .untrusted)
        #expect(CertificateProblem(errorDomain: "NSURLErrorDomain", code: -1009) == nil)
        #expect(CertificateProblem(errorDomain: "WebKitErrorDomain", code: -1202) == nil)
        for problem in CertificateProblem.allCases { #expect(!problem.explanation.isEmpty) }
    }

    @Test func sites() {
        #expect(SiteAddress.site(of: "www.example.com") == "example.com")
        #expect(SiteAddress.site(of: "news.example.com") == "example.com")
        #expect(SiteAddress.site(of: "example.com") == "example.com")
        #expect(SiteAddress.site(of: "www.bbc.co.uk") == "bbc.co.uk")
        #expect(SiteAddress.site(of: "www.mercadolibre.com.ar") == "mercadolibre.com.ar")
        #expect(SiteAddress.site(of: "someone.github.io") == "someone.github.io")
        #expect(SiteAddress.site(of: "192.168.1.10") == "192.168.1.10")
    }

    @Test func cookieDomains() {
        #expect(SiteAddress.cookieDomain(".example.com", matches: "www.example.com"))
        #expect(SiteAddress.cookieDomain("www.example.com", matches: "example.com"))
        #expect(SiteAddress.cookieDomain("accounts.example.com", matches: "example.com"))
        #expect(!SiteAddress.cookieDomain("example.org", matches: "example.com"))
        #expect(!SiteAddress.cookieDomain("notexample.com", matches: "example.com"))
    }

    @Test func agentsOnlyOpenWebPages() {
        #expect(SiteAddress.isAllowedForAgents(URL(string: "https://example.com")!))
        #expect(SiteAddress.isAllowedForAgents(URL(string: "http://localhost:3000")!))
        #expect(SiteAddress.isAllowedForAgents(URL(string: "about:blank")!))
        #expect(!SiteAddress.isAllowedForAgents(URL(string: "file:///etc/passwd")!))
        #expect(!SiteAddress.isAllowedForAgents(URL(string: "data:text/html,hi")!))
        #expect(!SiteAddress.isAllowedForAgents(URL(string: "javascript:alert(1)")!))
    }

    @Test func summaries() {
        let secure = SiteInfo(url: URL(string: "https://example.com/"), connection: .secure)
        #expect(secure.host == "example.com")
        #expect(secure.summary.contains("secure"))
        let broken = SiteInfo(url: URL(string: "https://expired.badssl.com/"), connection: .certificateError, certificateProblem: .expired)
        #expect(broken.summary.contains("expired"))
    }
}

@Suite struct NavigationReissueTests {
    let bank = URL(string: "https://bank.com/account/delete?confirm=1")!

    @Test func aPageCantTurnItsCrossSiteNavigationIntoTheUsersOwn() {
        #expect(!NavigationReissue.allowed(to: bank, from: URL(string: "https://evil.com/")!, startedByKoru: false))
        #expect(!NavigationReissue.allowed(to: bank, from: URL(string: "http://bank.com/")!, startedByKoru: false), "another scheme is another site")
    }

    @Test func korusOwnLoadsAndSameSiteNavigationsMayBeLoadedAgain() {
        #expect(NavigationReissue.allowed(to: bank, from: URL(string: "https://evil.com/")!, startedByKoru: true))
        #expect(NavigationReissue.allowed(to: bank, from: URL(string: "https://www.bank.com/")!, startedByKoru: false))
        #expect(!NavigationReissue.allowed(to: bank, from: nil, startedByKoru: false), "a pop-up a page opened acts for that page")
    }
}
