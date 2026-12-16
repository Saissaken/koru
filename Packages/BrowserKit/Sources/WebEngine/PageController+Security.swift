import AppKit
import BrowserCore
import Security
import WebKit

/// The site's certificate and refused loads, for the lock in the address pill and the site popover.
/// WebKit's default handling already refuses invalid certificates; Koru never offers a way around it.
extension PageController {
    /// The trust the system evaluated for the page: the open one, or the one refused for its certificate.
    public var serverTrust: SecTrust? {
        certificateFailure?.trust ?? webView.serverTrust
    }

    /// Who the certificate was issued to and by, and until when it's valid.
    public var certificateSummary: CertificateSummary? {
        guard let trust = serverTrust,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first else { return nil }
        let subject = SecCertificateCopySubjectSummary(leaf) as String? ?? ""
        let issuer = chain.count > 1 ? SecCertificateCopySubjectSummary(chain[1]) as String? : nil
        return CertificateSummary(subject: subject, issuer: issuer, validUntil: Self.notValidAfter(leaf))
    }

    private static func notValidAfter(_ certificate: SecCertificate) -> Date? {
        let key = kSecOIDX509V1ValidityNotAfter
        guard let values = SecCertificateCopyValues(certificate, [key] as CFArray, nil) as? [CFString: Any],
              let entry = values[key] as? [CFString: Any] else { return nil }
        if let number = entry[kSecPropertyKeyValue] as? NSNumber {
            return Date(timeIntervalSinceReferenceDate: number.doubleValue)
        }
        return entry[kSecPropertyKeyValue] as? Date
    }

    /// Whether the page is using the camera or the microphone right now.
    public var capturesCamera: Bool { webView.cameraCaptureState == .active }
    public var capturesMicrophone: Bool { webView.microphoneCaptureState == .active }

    /// Remembers a load refused for its certificate, so the address pill can warn about it.
    /// Returns whether the error was about the certificate.
    @discardableResult
    func noteCertificateFailure(_ error: any Error) -> Bool {
        let error = error as NSError
        guard let problem = CertificateProblem(errorDomain: error.domain, code: error.code) else { return false }
        let url = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL
            ?? (error.userInfo[NSURLErrorFailingURLStringErrorKey] as? String).flatMap(URL.init(string:))
        var trust: SecTrust?
        if let value = error.userInfo[NSURLErrorFailingURLPeerTrustErrorKey] {
            let object = value as AnyObject
            if CFGetTypeID(object) == SecTrustGetTypeID() { trust = (object as! SecTrust) }
        }
        certificateFailure = (problem, url, trust)
        return true
    }
}

extension PageController {
    @objc public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        noteCertificateFailure(error)
    }
}
