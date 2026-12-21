import Foundation

/// How safe the connection to the page is. Drives the lock in the address pill, the site
/// information popover and `site.info`.
public enum ConnectionSecurity: String, Codable, Sendable, CaseIterable {
    /// HTTPS, and everything on the page came over HTTPS.
    case secure
    /// HTTPS, but some images, scripts or frames came over plain HTTP.
    case mixedContent
    /// Plain HTTP: anyone on the network can read or change the page.
    case notSecure
    /// The site's certificate isn't valid, so Koru refused to open it.
    case certificateError
    /// The site's certificate isn't valid and you chose Visit Anyway for this session.
    case certificateBypassed
    /// A page on this Mac (`file:`), or a server on this Mac or the local network.
    case local
    /// A page another page wrote itself (`about:blank`, `data:`, `blob:`): it has no address of its
    /// own, so nothing tells who made it. A popup can be written this way by the page that opened it.
    case writtenByPage
    /// No page.
    case noPage

    public static func evaluate(url: URL?, hasOnlySecureContent: Bool, certificateProblem: CertificateProblem?,
                                certificateBypassed: Bool = false) -> ConnectionSecurity {
        if certificateProblem != nil { return .certificateError }
        if certificateBypassed, url?.scheme?.lowercased() == "https" { return .certificateBypassed }
        guard let url, let scheme = url.scheme?.lowercased() else { return .noPage }
        switch scheme {
        case "https":
            return hasOnlySecureContent ? .secure : .mixedContent
        case "http":
            return SiteAddress.isLocalHost(url.host) ? .local : .notSecure
        case "file":
            return .local
        case "about", "data", "blob":
            return .writtenByPage
        default:
            return .notSecure
        }
    }

    /// Whether the address pill shows a warning instead of a lock.
    public var isWarning: Bool { [.notSecure, .mixedContent, .certificateError, .certificateBypassed].contains(self) }

    /// SF Symbol for the address pill.
    public var symbol: String {
        switch self {
        case .secure: "lock.fill"
        case .mixedContent: "lock.trianglebadge.exclamationmark.fill"
        case .notSecure: "exclamationmark.triangle.fill"
        case .certificateError: "exclamationmark.octagon.fill"
        case .certificateBypassed: "lock.slash.fill"
        case .local: "info.circle"
        case .writtenByPage: "questionmark.circle"
        case .noPage: "info.circle"
        }
    }
}

/// Why a site's certificate was refused. Raw values are `NSURLError` codes.
public enum CertificateProblem: Int, Codable, Sendable, CaseIterable {
    case secureConnectionFailed = -1200
    case expired = -1201
    case untrusted = -1202
    case unknownRoot = -1203
    case notYetValid = -1204
    case clientCertificateRejected = -1205
    case clientCertificateRequired = -1206

    /// The problem for a failed load's `NSURLErrorDomain` code, or nil if it isn't about certificates.
    public init?(errorDomain: String, code: Int) {
        guard errorDomain == "NSURLErrorDomain" else { return nil }
        self.init(rawValue: code)
    }

    /// One plain English sentence. The UI translates it through the String Catalog.
    public var explanation: String {
        switch self {
        case .secureConnectionFailed: "Koru couldn't make a secure connection to this site."
        case .expired: "This site's certificate has expired."
        case .untrusted: "This site's certificate isn't trusted. Someone may be pretending to be the site."
        case .unknownRoot: "This site's certificate was issued by an authority your Mac doesn't trust."
        case .notYetValid: "This site's certificate isn't valid yet. Check your Mac's date and time."
        case .clientCertificateRejected: "The site rejected the certificate this Mac offered."
        case .clientCertificateRequired: "The site asks for a certificate from this Mac."
        }
    }
}

/// What a certificate says about who runs the site.
public struct CertificateSummary: Codable, Equatable, Sendable {
    /// The name the certificate was issued to, like "example.com".
    public var subject: String
    /// Who issued it, like "DigiCert Global G3 TLS ECC SHA384 2020 CA1".
    public var issuer: String?
    public var validUntil: Date?

    public init(subject: String, issuer: String? = nil, validUntil: Date? = nil) {
        self.subject = subject
        self.issuer = issuer
        self.validUntil = validUntil
    }
}

/// Everything Koru knows about a tab's site. Returned by `site.info` and shown in the popover.
public struct SiteInfo: Codable, Equatable, Sendable {
    public var url: URL?
    public var host: String?
    public var connection: ConnectionSecurity
    public var certificate: CertificateSummary?
    public var certificateProblem: CertificateProblem?
    /// Cookies the site keeps in this profile.
    public var cookieCount: Int?
    public var usesCamera: Bool
    public var usesMicrophone: Bool

    public init(
        url: URL?, connection: ConnectionSecurity, certificate: CertificateSummary? = nil,
        certificateProblem: CertificateProblem? = nil, cookieCount: Int? = nil,
        usesCamera: Bool = false, usesMicrophone: Bool = false
    ) {
        self.url = url
        host = url?.host
        self.connection = connection
        self.certificate = certificate
        self.certificateProblem = certificateProblem
        self.cookieCount = cookieCount
        self.usesCamera = usesCamera
        self.usesMicrophone = usesMicrophone
    }

    /// A short sentence for agents and the command line.
    public var summary: String {
        let site = host ?? url?.absoluteString ?? "This page"
        switch connection {
        case .secure: return "\(site): the connection is secure."
        case .mixedContent: return "\(site): the connection is secure, but some parts of the page came over plain HTTP."
        case .notSecure: return "\(site): the connection is not secure (HTTP). Don't enter passwords or card numbers."
        case .certificateError: return "\(site): \(certificateProblem?.explanation ?? "The certificate isn't valid.") Koru didn't open it."
        case .certificateBypassed: return "\(site): the certificate isn't valid; you chose to open it anyway for this session. Don't enter passwords or card numbers."
        case .local: return "\(site): a page on this Mac or the local network."
        case .writtenByPage: return "\(site): a page written by another page. Koru can't tell who made it; don't enter passwords or card numbers."
        case .noPage: return "No page is open."
        }
    }
}

/// Matching sites to cookies and website data records.
public enum SiteAddress {
    /// localhost, 127.x, ::1 and *.local: plain HTTP there isn't a warning.
    public static func isLocalHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]")), !host.isEmpty else { return false }
        return host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local")
            || host == "::1" || isLoopbackIPv4(host)
    }

    /// 127.0.0.1 to 127.255.255.255. Not "127.0.0.1.example.com", which any site can be.
    static func isLoopbackIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts[0] == "127" && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isASCII) && UInt8($0) != nil }
    }

    /// Whether a cookie domain (".example.com" or "example.com") belongs to `host`'s site,
    /// in either direction: a cookie for example.com counts for www.example.com and the reverse.
    public static func cookieDomain(_ domain: String, matches host: String) -> Bool {
        let cookie = domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let site = site(of: host)
        guard !cookie.isEmpty, !site.isEmpty else { return false }
        return cookie == site || cookie.hasSuffix("." + site)
    }

    /// The site a host belongs to, without "www." and other subdomains, like WebKit's data record names:
    /// "news.example.com" → "example.com". Knows the common two-part endings like "co.uk" and "com.ar".
    public static func site(of host: String) -> String {
        let labels = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")).split(separator: ".").map(String.init)
        guard labels.count > 2, !labels.allSatisfy({ Int($0) != nil }) else { return labels.joined(separator: ".") }
        let lastTwo = labels.suffix(2).joined(separator: ".")
        let countryEnding = labels.last!.count == 2 && secondLevel.contains(labels[labels.count - 2])
        let keep = twoPartEndings.contains(lastTwo) || countryEnding ? 3 : 2
        return labels.suffix(keep).joined(separator: ".")
    }

    /// "co.uk", "com.ar" and the like: the site is one label more.
    private static let secondLevel: Set<String> = ["co", "com", "net", "org", "gov", "gob", "edu", "ac", "ne", "or"]
    private static let twoPartEndings: Set<String> = ["github.io", "pages.dev", "vercel.app", "netlify.app", "herokuapp.com"]

    /// Schemes agents may open. Agents never get `file:` (your files) or `data:`/`javascript:` pages.
    public static func isAllowedForAgents(_ url: URL) -> Bool {
        switch url.scheme?.lowercased() {
        case "http", "https": true
        case "about": url.absoluteString.lowercased() == "about:blank"
        default: false
        }
    }
}

/// When Koru may cancel a navigation and load it again itself (to drop tracking parameters or
/// change the user agent). A load Koru starts counts as the user's own: WebKit sends SameSite=Strict
/// cookies and `Sec-Fetch-Site: none`. Doing that for a page's cross-site navigation would let any
/// page make signed-in requests to another site, so it is only allowed for loads Koru started and
/// for navigations that stay on the same site.
public enum NavigationReissue {
    public static func allowed(to target: URL, from current: URL?, startedByKoru: Bool) -> Bool {
        if startedByKoru { return true }
        guard let current, let currentHost = current.host, let targetHost = target.host else { return false }
        return current.scheme?.lowercased() == target.scheme?.lowercased()
            && SiteAddress.site(of: currentHost) == SiteAddress.site(of: targetHost)
    }
}
