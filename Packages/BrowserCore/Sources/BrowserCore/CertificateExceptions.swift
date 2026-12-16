import Foundation

// "Visit Anyway" on a certificate error: for one site, one certificate and this session only.
// Never for a site that must use HTTPS (HSTS): those are the sites where a bad certificate most
// likely means someone is in the middle, and browsers refuse to let you past.

/// The certificates a person chose to accept in one profile, kept in memory only: quitting Koru
/// forgets them. Also the hosts that asked for HSTS this session, which never get the choice.
public struct CertificateExceptions: Sendable, Equatable {
    /// host → SHA-256 of the leaf certificates accepted for it.
    private var accepted: [String: Set<Data>] = [:]
    /// host → whether its HSTS covers its subdomains too.
    private var strict: [String: Bool] = [:]
    /// The full HSTS preload list, once loaded. The built-in part (`HSTSPreload`) always counts.
    public var preload: HSTSPreloadList?

    public init(preload: HSTSPreloadList? = nil) {
        self.preload = preload
    }

    /// Problems that "Visit Anyway" can get past: the certificate itself is wrong. A failed
    /// handshake or a client certificate isn't something accepting the site's certificate fixes.
    public static func isBypassable(_ problem: CertificateProblem) -> Bool {
        switch problem {
        case .expired, .untrusted, .unknownRoot, .notYetValid: true
        case .secureConnectionFailed, .clientCertificateRejected, .clientCertificateRequired: false
        }
    }

    /// Whether the error page may offer "Visit Anyway" for `host`.
    public func offersVisitAnyway(host: String?, problem: CertificateProblem?) -> Bool {
        guard let problem, Self.isBypassable(problem), let host = Self.normalized(host) else { return false }
        return !requiresHTTPS(host)
    }

    /// Accepts `certificate` (its SHA-256) for `host` until Koru quits. Returns false, and accepts
    /// nothing, when the host must use HTTPS.
    @discardableResult
    public mutating func accept(host: String, certificate: Data) -> Bool {
        guard let host = Self.normalized(host), !requiresHTTPS(host), !certificate.isEmpty else { return false }
        accepted[host, default: []].insert(certificate)
        return true
    }

    /// Whether the person accepted exactly this certificate for exactly this host. A different
    /// certificate, or another host with the same one, is refused again.
    public func accepts(host: String?, certificate: Data) -> Bool {
        guard let host = Self.normalized(host), !requiresHTTPS(host) else { return false }
        return accepted[host]?.contains(certificate) == true
    }

    /// No certificate was accepted yet, so there is nothing to look up.
    public var isEmpty: Bool { accepted.isEmpty }

    /// Records a `Strict-Transport-Security` header a host sent over HTTPS. `max-age=0` forgets
    /// it, like the standard says. A host with an accepted certificate is skipped: its header may
    /// have come over that connection, and the standard says to ignore those.
    public mutating func noteStrictTransportSecurity(_ header: String, host: String?) {
        guard let host = Self.normalized(host), accepted[host] == nil,
              let policy = Self.parseStrictTransportSecurity(header) else { return }
        if policy.maxAge > 0 {
            strict[host] = policy.includeSubdomains
        } else {
            strict[host] = nil
        }
    }

    /// The host is on the HSTS preload list, or asked for HSTS during this session (itself, or a
    /// parent domain with includeSubDomains).
    public func requiresHTTPS(_ host: String) -> Bool {
        guard let host = Self.normalized(host) else { return false }
        if HSTSPreload.contains(host) || preload?.contains(host) == true { return true }
        if strict[host] != nil { return true }
        var parent = Substring(host)
        while let dot = parent.firstIndex(of: ".") {
            parent = parent[parent.index(after: dot)...]
            if strict[String(parent)] == true { return true }
        }
        return false
    }

    /// The parts of a `Strict-Transport-Security` header that matter. nil when it has no valid max-age.
    static func parseStrictTransportSecurity(_ header: String) -> (maxAge: Int, includeSubdomains: Bool)? {
        var maxAge: Int?
        var subdomains = false
        for directive in header.split(separator: ";") {
            let parts = directive.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            switch parts.first?.lowercased() {
            case "max-age":
                guard parts.count == 2 else { return nil }
                let value = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                guard maxAge == nil, let seconds = Int(value), seconds >= 0 else { return nil }
                maxAge = seconds
            case "includesubdomains":
                subdomains = true
            default:
                continue
            }
        }
        return maxAge.map { ($0, subdomains) }
    }

    static func normalized(_ host: String?) -> String? {
        guard let host = host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".[]")), !host.isEmpty else { return nil }
        return host
    }
}

/// The whole HSTS preload list, as `scripts/hsts_preload.py` writes it from Chromium's copy every
/// week: one host per line, `=host` for a host without its subdomains, `#` for comments.
public struct HSTSPreloadList: Sendable, Equatable {
    private var withSubdomains: Set<String> = []
    private var exact: Set<String> = []

    public init(text: String) {
        for line in text.split(whereSeparator: \.isNewline) {
            let entry = line.trimmingCharacters(in: .whitespaces)
            if entry.isEmpty || entry.hasPrefix("#") { continue }
            if entry.hasPrefix("=") {
                if let host = CertificateExceptions.normalized(String(entry.dropFirst())) { exact.insert(host) }
            } else if let host = CertificateExceptions.normalized(entry) {
                withSubdomains.insert(host)
            }
        }
    }

    public var count: Int { withSubdomains.count + exact.count }

    /// Whether `host` is on the list itself, or under a domain listed with its subdomains.
    public func contains(_ host: String) -> Bool {
        guard let host = CertificateExceptions.normalized(host) else { return false }
        if exact.contains(host) { return true }
        var candidate = Substring(host)
        while true {
            if withSubdomains.contains(String(candidate)) { return true }
            guard let dot = candidate.firstIndex(of: ".") else { return false }
            candidate = candidate[candidate.index(after: dot)...]
        }
    }
}

/// The part of the HSTS preload list (hstspreload.org) built into the code, so it holds even
/// without the full list (`HSTSPreloadList`): the whole top-level domains on it and the
/// best-known sites people sign in to, where a bad certificate almost always means an attack.
/// Each entry covers its subdomains too, which is stricter than the list for a few of them,
/// never looser.
public enum HSTSPreload {
    /// Top-level domains preloaded as a whole by their registries (Google's, and fTLD's .bank and .insurance).
    static let topLevelDomains: Set<String> = [
        "android", "app", "bank", "boo", "channel", "chrome", "dad", "day", "dev", "eat", "esq", "fly",
        "foo", "gle", "gmail", "google", "hangout", "how", "ing", "insurance", "meme", "mov", "new",
        "nexus", "page", "phd", "prof", "rsvp", "soy", "youtube", "zip",
    ]

    /// Well-known preloaded sites: sign-in, mail, money, code and security.
    static let sites: Set<String> = [
        "1password.com", "accounts.firefox.com", "amazon.com", "apple.com", "binance.com",
        "bitwarden.com", "cloudflare.com", "coinbase.com", "dropbox.com", "duckduckgo.com",
        "facebook.com", "github.com", "gitlab.com", "gmail.com", "google.com", "icloud.com",
        "instagram.com", "lastpass.com", "linkedin.com", "live.com", "messenger.com",
        "microsoft.com", "mozilla.org", "office.com", "outlook.com", "paypal.com", "proton.me",
        "protonmail.com", "signal.org", "stripe.com", "torproject.org", "twitter.com",
        "whatsapp.com", "wikipedia.org", "x.com", "youtube.com",
    ]

    /// Whether `host` or a domain above it is preloaded.
    public static func contains(_ host: String) -> Bool {
        guard let host = CertificateExceptions.normalized(host) else { return false }
        if let tld = host.split(separator: ".").last, topLevelDomains.contains(String(tld)) { return true }
        var candidate = Substring(host)
        while true {
            if sites.contains(String(candidate)) { return true }
            guard let dot = candidate.firstIndex(of: ".") else { return false }
            candidate = candidate[candidate.index(after: dot)...]
        }
    }
}
