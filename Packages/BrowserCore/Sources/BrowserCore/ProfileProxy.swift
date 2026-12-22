import Foundation

/// A proxy a profile's pages go through: an HTTP proxy (CONNECT) or SOCKS5, on a host and port.
/// The password, when there is one, lives in the Keychain under the profile's id, never here.
///
/// What it can't do, with today's public WebKit API (privacy audit P-4, ZZ-3): HTTP/3 and
/// WebTransport go straight to the site, and connections already open when the proxy changes
/// stay as they were until Koru restarts. DNS goes through macOS: WebKit has no resolver per
/// data store, so there is no DNS-over-HTTPS per profile.
public struct ProfileProxy: Hashable, Codable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable {
        case http, socks5

        /// The kind typed in a command: `http`, `https`, `connect`, `socks`, `socks5`, any case.
        public static func parse(_ text: String) -> Kind? {
            switch text.trimmingCharacters(in: .whitespaces).lowercased() {
            case "http", "https", "connect": .http
            case "socks", "socks5": .socks5
            default: nil
            }
        }
    }

    public var kind: Kind
    public var host: String
    public var port: Int
    /// The user name for the proxy, or nil when it asks for none. Its password is in the Keychain.
    public var username: String?

    public init(kind: Kind, host: String, port: Int, username: String? = nil) {
        self.kind = kind
        self.host = host
        self.port = port
        self.username = username
    }

    /// Ports a proxy can listen on.
    public static let ports = 1...65535

    /// A proxy from what was typed, or the reason it isn't one. The host may be a name, an IPv4
    /// address or an IPv6 address (with or without brackets); a scheme or a port typed into it is
    /// refused, so `port` is the only place a port goes.
    public static func parse(kind: String, host: String, port: Int, username: String? = nil) throws -> ProfileProxy {
        guard let parsedKind = Kind.parse(kind) else { throw CommandError.invalidValue("proxy type (http or socks5)", kind) }
        guard let cleanHost = cleanedHost(host) else { throw CommandError.invalidValue("proxy host", host) }
        guard ports.contains(port) else { throw CommandError.invalidValue("port (1 to 65535)", String(port)) }
        let user = username?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ProfileProxy(kind: parsedKind, host: cleanHost, port: port, username: user?.isEmpty == false ? user : nil)
    }

    /// The host without spaces or IPv6 brackets, or nil when it can't be one.
    static func cleanedHost(_ typed: String) -> String? {
        var host = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        guard !host.isEmpty, host.count <= 253 else { return nil }
        if host.contains(":") {
            // IPv6: hex digits, colons and dots (an IPv4 tail) only.
            let allowed = CharacterSet(charactersIn: "0123456789abcdefABCDEF:.")
            let colons = host.filter { $0 == ":" }.count
            return colons >= 2 && host.unicodeScalars.allSatisfy(allowed.contains) ? host.lowercased() : nil
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-.")
        let lower = host.lowercased()
        guard lower.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        let labels = lower.split(separator: ".", omittingEmptySubsequences: false)
        let valid = labels.allSatisfy { !$0.isEmpty && $0.count <= 63 && !$0.hasPrefix("-") && !$0.hasSuffix("-") }
        return valid ? lower : nil
    }

    /// How Settings and command results show it: `SOCKS5 proxy.example.com:1080`.
    public var summary: String {
        let shownHost = host.contains(":") ? "[\(host)]" : host
        let name = kind == .http ? "HTTP" : "SOCKS5"
        return "\(name) \(username.map { "\($0)@" } ?? "")\(shownHost):\(port)"
    }
}
