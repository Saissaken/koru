import Foundation

/// Where Koru's error page loads. Normally at the address that failed, so the address bar, Reload
/// and history keep it. WebKit refuses some addresses outright, though (the ports the Fetch
/// standard calls bad, like `http://127.0.0.1:9/`): it shows a blank page for them and reports no
/// failure, and it refuses an error page there too. That used to leave the tab blank. Koru stops
/// those loads itself and shows the error page at a stand-in address: a host that never resolves
/// (RFC 2606), its own origin that no page can reach, carrying the address that failed so Koru
/// still shows that one.
public enum ErrorPageAddress {
    static let standInHost = "error-page.koru.invalid"
    static let addressItem = "address"

    /// An http or https address WebKit never connects to, because of its port. WebKit doesn't
    /// report those as failures: it shows a blank page instead, so Koru stops them first.
    public static func isRefused(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              url.host?.isEmpty == false, let port = url.port else { return false }
        return port <= 0 || port >= 65535 || badPorts.contains(port)
    }

    /// Whether the error page can load at the address that failed.
    public static func loadsAt(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              url.host?.isEmpty == false else { return false }
        return !isRefused(url) && !isStandIn(url)
    }

    /// The address the error page for `failed` loads at when it can't load at `failed` itself.
    public static func standIn(for failed: URL) -> URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = standInHost
        parts.path = "/"
        parts.queryItems = [URLQueryItem(name: addressItem, value: failed.absoluteString)]
        return parts.url ?? URL(string: "https://\(standInHost)/")!
    }

    public static func isStandIn(_ url: URL) -> Bool {
        url.host?.lowercased() == standInHost
    }

    /// The address a stand-in stands for. nil for any other address, and for a "stand-in" of an
    /// address WebKit doesn't refuse: Koru never makes those, so only a page could have.
    public static func failedAddress(behind url: URL) -> URL? {
        guard isStandIn(url) else { return nil }
        let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == addressItem }?.value
        guard let failed = value.flatMap(URL.init(string:)), !loadsAt(failed), !isStandIn(failed) else { return nil }
        return failed
    }

    /// The address to show for `url`: the failed one for a stand-in, else `url` itself.
    public static func shown(_ url: URL) -> URL {
        failedAddress(behind: url) ?? url
    }

    /// https://fetch.spec.whatwg.org/#bad-port
    static let badPorts: Set<Int> = [
        1, 7, 9, 11, 13, 15, 17, 19, 20, 21, 22, 23, 25, 37, 42, 43, 53, 69, 77, 79, 87, 95, 101, 102,
        103, 104, 109, 110, 111, 113, 115, 117, 119, 123, 135, 137, 139, 143, 161, 179, 389, 427, 465,
        512, 513, 514, 515, 526, 530, 531, 532, 540, 548, 554, 556, 563, 587, 601, 636, 989, 990, 993,
        995, 1719, 1720, 1723, 2049, 3659, 4045, 4190, 5060, 5061, 6000, 6566, 6665, 6666, 6667, 6668,
        6669, 6679, 6697, 10080,
    ]
}
