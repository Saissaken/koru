import Foundation

/// HTTPS first, like Safari and Chrome: an `http://` address is tried over HTTPS, and only if that
/// fails does the page load over HTTP, for that site, until Koru quits.
public enum HTTPSUpgrade {
    /// The HTTPS address to try instead of `url`, or nil when it should load as it is: not HTTP,
    /// a port other than 80, or a local name or address that rarely has a certificate.
    public static func upgraded(_ url: URL, skipping fallbackHosts: Set<String> = []) -> URL? {
        guard url.scheme?.lowercased() == "http", let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        if let port = url.port, port != 80 { return nil }
        if fallbackHosts.contains(host) || isLocal(host) { return nil }
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = "https"
        parts.port = nil
        return parts.url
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
