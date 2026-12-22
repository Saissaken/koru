import Foundation

// A list of sites, normalized the same way everywhere. The ad blocker began it; site rules, dark
// pages, cookie banners, WebRTC protection and user agents use it too, so it stays in the core.

/// Sites where the user turned blocking off. Stored by the feature as JSON.
public struct AdBlockSites: Codable, Hashable, Sendable {
    /// Sorted, unique, lowercase hosts without a leading "www.".
    public private(set) var allowed: [String]

    public init(allowed: [String] = []) {
        self.allowed = Array(Set(allowed.compactMap(Self.normalize))).sorted()
    }

    private enum CodingKeys: String, CodingKey {
        case allowed
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(allowed: try container.decodeIfPresent([String].self, forKey: .allowed) ?? [])
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(allowed, forKey: .allowed)
    }

    /// The site to show and store for a page: lowercase host without "www.". nil for non-http(s) or no host.
    public static func site(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", let host = url.host else { return nil }
        return site(host: host)
    }

    /// Also accepts a typed value like "https://www.Example.com/path" or "example.com"; nil if it isn't a host.
    public static func normalize(_ text: String) -> String? {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let schemeEnd = rest.range(of: "://") {
            let scheme = rest[..<schemeEnd.lowerBound]
            guard scheme == "http" || scheme == "https" else { return nil }
            rest = String(rest[schemeEnd.upperBound...])
        }
        if let end = rest.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) {
            rest = String(rest[..<end])
        }
        if let at = rest.lastIndex(of: "@") {
            rest = String(rest[rest.index(after: at)...])
        }
        if let colon = rest.firstIndex(of: ":") {
            // Only a port may follow the host; "about:blank" and "mailto:x" are not hosts.
            let port = rest[rest.index(after: colon)...]
            guard !port.isEmpty, port.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            rest = String(rest[..<colon])
        }
        return site(host: rest)
    }

    /// True when the host or one of its parent domains is allowed.
    public func isAllowed(_ host: String) -> Bool {
        guard var candidate = Self.site(host: host) else { return false }
        while true {
            if allowed.contains(candidate) { return true }
            guard let dot = candidate.firstIndex(of: ".") else { return false }
            candidate = String(candidate[candidate.index(after: dot)...])
        }
    }

    public mutating func setAllowed(_ site: String, _ isAllowed: Bool) {
        guard let site = Self.normalize(site) else { return }
        if isAllowed {
            guard !allowed.contains(site) else { return }
            allowed.append(site)
            allowed.sort()
        } else {
            allowed.removeAll { $0 == site }
        }
    }

    static func site(host: String) -> String? {
        var host = host.lowercased()
        if host.hasSuffix(".") { host.removeLast() }
        host = HostName.withoutWWW(host)
        return HostName.plainDomain(Substring(host))
    }
}
