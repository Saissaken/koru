import Foundation

/// HTTPS first, like Safari and Chrome: an `http://` address Koru loads (typed, opened from ⌘T, a
/// tab restored) is tried over HTTPS. If no secure connection can be made, Koru says so and asks
/// first (`PageFailure.httpsUnavailable`); Continue loads it over HTTP, for that site, until Koru quits. Links a page follows are never re-issued by Koru: that
/// would turn the page's request into the browser's own and send SameSite=Strict cookies with it.
public enum HTTPSUpgrade {
    /// Whether a failed HTTPS attempt means the site has no HTTPS, so Koru offers HTTP: only when no secure connection could be
    /// made. Certificate errors are shown, not silently downgraded. Codes are `NSURLError…` values.
    public static func fallsBack(afterErrorCode code: Int) -> Bool {
        [
            -1001, // timedOut
            -1004, // cannotConnectToHost
            -1005, // networkConnectionLost
            -1200, // secureConnectionFailed: nothing speaks TLS on port 443
        ].contains(code)
    }

    /// The HTTPS address to try instead of `url`, or nil when it should load as it is: not HTTP,
    /// a port other than 80, or a local name or address that rarely has a certificate.
    public static func upgraded(_ url: URL, skipping fallbackHosts: Set<String> = []) -> URL? {
        guard url.scheme?.lowercased() == "http", let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        if let port = url.port, port != 80 { return nil }
        if fallbackHosts.contains(host) || isLocal(host) { return nil }
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = "https"
        parts.port = nil
        // Only the scheme changes. Foundation can rewrite a host it can't parse (a long run of
        // "(" did on Linux): then the page loads as it is rather than somewhere else.
        guard let secure = parts.url, secure.host?.lowercased() == host else { return nil }
        return secure
    }

    /// localhost, `.local`, `.test`, single-label names and IP addresses.
    public static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || !host.contains(".") { return true }
        for suffix in [".localhost", ".local", ".test", ".internal", ".home.arpa", ".lan"] where host.hasSuffix(suffix) { return true }
        if host.contains(":") { return true } // IPv6
        let labels = host.split(separator: ".")
        if labels.count == 4, labels.allSatisfy({ UInt8($0) != nil }) { return true } // IPv4
        return false
    }
}
