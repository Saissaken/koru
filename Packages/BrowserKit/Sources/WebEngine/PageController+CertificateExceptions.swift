import BrowserCore
import CryptoKit
import Foundation
import Security
import WebKit

/// The certificates accepted with Visit Anyway in one profile, until Koru quits. Kept per website
/// data store, so a private window and each profile have their own, and popups share their
/// opener's.
@MainActor
final class CertificateExceptionStore {
    private static let stores = NSMapTable<WKWebsiteDataStore, CertificateExceptionStore>.weakToStrongObjects()

    static func of(_ dataStore: WKWebsiteDataStore) -> CertificateExceptionStore {
        if let store = stores.object(forKey: dataStore) { return store }
        let store = CertificateExceptionStore()
        stores.setObject(store, forKey: dataStore)
        return store
    }

    var exceptions = CertificateExceptions()

    /// Reads the full HSTS preload list the app carries (`App/hsts-preload.txt`), the first time a
    /// certificate error needs it: about 150,000 names, so not on every connection.
    func loadPreloadList() {
        guard exceptions.preload == nil else { return }
        let text = Bundle.main.url(forResource: "hsts-preload", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        exceptions.preload = HSTSPreloadList(text: text)
    }
}

/// Visit Anyway on a certificate error. Accepting a certificate is for that host and that exact
/// certificate: a different one, even on the same site, is refused again. Sites that must use
/// HTTPS never get the choice (`CertificateExceptions.offersVisitAnyway`).
extension PageController {
    private var certificateExceptions: CertificateExceptionStore { .of(webView.configuration.websiteDataStore) }

    /// SHA-256 of the site's own certificate, the first in the chain.
    private static func fingerprint(of trust: SecTrust?) -> Data? {
        guard let trust, let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else { return nil }
        return Data(SHA256.hash(data: SecCertificateCopyData(leaf) as Data))
    }

    /// Whether the certificate error on screen may offer Visit Anyway.
    var offersVisitAnyway: Bool {
        guard let failure = certificateFailure, Self.fingerprint(of: failure.trust) != nil else { return false }
        certificateExceptions.loadPreloadList()
        return certificateExceptions.exceptions.offersVisitAnyway(host: failure.url?.host, problem: failure.problem)
    }

    /// The host is on the HSTS preload list or asked for HSTS in this profile this session: it
    /// never gets plain HTTP from Koru (`site.continueOverHTTP`) nor Visit Anyway.
    func siteRequiresHTTPS(_ host: String?) -> Bool {
        guard let host else { return false }
        certificateExceptions.loadPreloadList()
        return certificateExceptions.exceptions.requiresHTTPS(host)
    }

    /// `site.visitAnyway`: accepts the refused certificate for its host until Koru quits, and opens
    /// the page again.
    public func visitAnyway() throws {
        guard let failure = certificateFailure, let url = failure.url, let host = url.host else {
            throw CommandError.unavailable("This page has no certificate error.")
        }
        guard offersVisitAnyway, let fingerprint = Self.fingerprint(of: failure.trust),
              certificateExceptions.exceptions.accept(host: host, certificate: fingerprint) else {
            throw CommandError.unavailable("Koru can't open \(host) with this certificate: the site must use a secure connection, or the problem isn't the certificate.")
        }
        load(url)
    }

    /// A server's certificate: trusted when it is one accepted for that host, otherwise WebKit decides.
    func answerServerTrust(_ challenge: URLAuthenticationChallenge) -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        let exceptions = certificateExceptions.exceptions
        guard !exceptions.isEmpty, let trust = space.serverTrust, let fingerprint = Self.fingerprint(of: trust),
              exceptions.accepts(host: space.host, certificate: fingerprint) else { return (.performDefaultHandling, nil) }
        return (.useCredential, URLCredential(trust: trust))
    }

    /// Whether the page that just committed came over an accepted certificate, for the lock.
    func pageUsesAcceptedCertificate() -> Bool {
        let exceptions = certificateExceptions.exceptions
        guard !exceptions.isEmpty, let url = webView.url, url.scheme?.lowercased() == "https",
              let fingerprint = Self.fingerprint(of: webView.serverTrust) else { return false }
        return exceptions.accepts(host: url.host, certificate: fingerprint)
    }

    /// Remembers a site that asked for HSTS, so it never gets Visit Anyway this session.
    func noteStrictTransportSecurity(_ response: URLResponse) {
        guard let response = response as? HTTPURLResponse, response.url?.scheme?.lowercased() == "https",
              let header = response.value(forHTTPHeaderField: "Strict-Transport-Security") else { return }
        certificateExceptions.exceptions.noteStrictTransportSecurity(header, host: response.url?.host)
    }
}
