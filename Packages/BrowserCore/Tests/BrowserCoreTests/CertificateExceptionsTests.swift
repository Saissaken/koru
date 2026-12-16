import Foundation
import Testing
@testable import BrowserCore

@Suite struct CertificateExceptionsTests {
    let certificate = Data([1, 2, 3])
    let other = Data([4, 5, 6])

    @Test func offersVisitAnywayOnlyForProblemsWithTheCertificate() {
        let exceptions = CertificateExceptions()
        for problem in [CertificateProblem.expired, .untrusted, .unknownRoot, .notYetValid] {
            #expect(exceptions.offersVisitAnyway(host: "self-signed.example", problem: problem))
        }
        for problem in [CertificateProblem.secureConnectionFailed, .clientCertificateRejected, .clientCertificateRequired] {
            #expect(!exceptions.offersVisitAnyway(host: "self-signed.example", problem: problem))
        }
        #expect(!exceptions.offersVisitAnyway(host: "self-signed.example", problem: nil))
        #expect(!exceptions.offersVisitAnyway(host: nil, problem: .expired))
        #expect(!exceptions.offersVisitAnyway(host: "", problem: .expired))
    }

    @Test func neverForPreloadedSites() {
        let exceptions = CertificateExceptions()
        for host in ["google.com", "accounts.google.com", "WWW.PayPal.com", "github.com.", "my.app", "koru.dev", "x.bank"] {
            #expect(HSTSPreload.contains(host), "\(host)")
            #expect(!exceptions.offersVisitAnyway(host: host, problem: .expired), "\(host)")
        }
        for host in ["router.local", "192.168.1.1", "example.com", "notgoogle.com", "github.com.evil.example", "app.example"] {
            #expect(!HSTSPreload.contains(host), "\(host)")
        }
    }

    @Test func theFullPreloadListCounts() {
        let list = HSTSPreloadList(text: """
        # Generated from Chromium's list.
        hsts-everywhere.example
        =only-this.example

        """)
        #expect(list.count == 2)
        #expect(list.contains("hsts-everywhere.example"))
        #expect(list.contains("deep.sub.HSTS-everywhere.example."))
        #expect(list.contains("only-this.example"))
        #expect(!list.contains("sub.only-this.example"))
        #expect(!list.contains("example"))

        var exceptions = CertificateExceptions()
        #expect(exceptions.offersVisitAnyway(host: "a.hsts-everywhere.example", problem: .expired))
        exceptions.preload = list
        #expect(!exceptions.offersVisitAnyway(host: "a.hsts-everywhere.example", problem: .expired))
        do { let accepted = exceptions.accept(host: "only-this.example", certificate: certificate); #expect(!accepted) }
        #expect(exceptions.offersVisitAnyway(host: "sub.only-this.example", problem: .expired))
        #expect(!exceptions.offersVisitAnyway(host: "github.com", problem: .expired), "the built-in part still counts")
    }

    @Test func acceptsOnlyThatCertificateForThatHost() {
        var exceptions = CertificateExceptions()
        #expect(exceptions.isEmpty)
        #expect(!exceptions.accepts(host: "intranet.example", certificate: certificate))
        do { let accepted = exceptions.accept(host: "Intranet.Example", certificate: certificate); #expect(accepted) }
        #expect(!exceptions.isEmpty)
        #expect(exceptions.accepts(host: "intranet.example", certificate: certificate))
        #expect(!exceptions.accepts(host: "intranet.example", certificate: other))
        #expect(!exceptions.accepts(host: "www.intranet.example", certificate: certificate))
        #expect(!exceptions.accepts(host: nil, certificate: certificate))
        do { let accepted = exceptions.accept(host: "github.com", certificate: certificate); #expect(!accepted) }
        #expect(!exceptions.accepts(host: "github.com", certificate: certificate))
        do { let accepted = exceptions.accept(host: "intranet.example", certificate: Data()); #expect(!accepted) }
    }

    @Test func sitesThatAskedForHSTSNeverGetTheChoice() {
        var exceptions = CertificateExceptions()
        exceptions.noteStrictTransportSecurity("max-age=31536000; includeSubDomains", host: "bank.example")
        exceptions.noteStrictTransportSecurity("max-age=600", host: "shop.example")
        #expect(!exceptions.offersVisitAnyway(host: "bank.example", problem: .expired))
        #expect(!exceptions.offersVisitAnyway(host: "login.bank.example", problem: .expired))
        #expect(!exceptions.offersVisitAnyway(host: "shop.example", problem: .expired))
        #expect(exceptions.offersVisitAnyway(host: "cdn.shop.example", problem: .expired))
        do { let accepted = exceptions.accept(host: "login.bank.example", certificate: certificate); #expect(!accepted) }

        exceptions.noteStrictTransportSecurity("max-age=0", host: "shop.example")
        #expect(exceptions.offersVisitAnyway(host: "shop.example", problem: .expired))
    }

    @Test func headersFromAnAcceptedCertificateDontCount() {
        var exceptions = CertificateExceptions()
        do { let accepted = exceptions.accept(host: "intranet.example", certificate: certificate); #expect(accepted) }
        exceptions.noteStrictTransportSecurity("max-age=31536000", host: "intranet.example")
        #expect(exceptions.accepts(host: "intranet.example", certificate: certificate))
    }

    @Test func parsesStrictTransportSecurity() {
        func parse(_ header: String) -> [Int]? {
            CertificateExceptions.parseStrictTransportSecurity(header).map { [$0.maxAge, $0.includeSubdomains ? 1 : 0] }
        }
        #expect(parse("max-age=31536000") == [31_536_000, 0])
        #expect(parse("Max-Age=\"300\" ; INCLUDESUBDOMAINS; preload") == [300, 1])
        #expect(parse("includeSubDomains") == nil)
        #expect(parse("max-age=abc") == nil)
        #expect(parse("max-age=-1") == nil)
        #expect(parse("max-age=1; max-age=2") == nil)
        #expect(parse("") == nil)
    }

    @Test func lockSaysTheSiteWasOpenedAnyway() {
        let url = URL(string: "https://intranet.example/")
        #expect(ConnectionSecurity.evaluate(url: url, hasOnlySecureContent: true, certificateProblem: nil, certificateBypassed: true) == .certificateBypassed)
        #expect(ConnectionSecurity.evaluate(url: url, hasOnlySecureContent: true, certificateProblem: .expired, certificateBypassed: true) == .certificateError)
        #expect(ConnectionSecurity.evaluate(url: URL(string: "http://intranet.example/"), hasOnlySecureContent: false,
                                            certificateProblem: nil, certificateBypassed: true) == .notSecure)
        #expect(ConnectionSecurity.certificateBypassed.isWarning)
        let info = SiteInfo(url: url, connection: .certificateBypassed)
        #expect(info.summary.contains("anyway"))
    }
}
