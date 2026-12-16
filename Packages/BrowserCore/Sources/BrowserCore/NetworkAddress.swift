import Foundation

/// Whether a host is on the public internet, or on this Mac or a private network.
/// Reads every way a URL can spell an address: dotted, decimal (`2130706433`), octal (`0177.1`),
/// hex (`0x7f.1`), short forms (`127.1`), IPv6 with brackets, zones, IPv4-mapped and NAT64 forms.
/// It looks at the name only: a public name whose DNS answer is a private address still counts as
/// public (resolving names is the network layer's job).
public enum NetworkAddress {
    /// True only for a host that names a public address or a public-looking domain name.
    public static func isPublic(_ host: String?) -> Bool {
        guard let host = normalized(host) else { return false }
        if host.contains("%") { return false } // An IPv6 zone: always link-local.
        if let bytes = ipv6(host) { return isPublicIPv6(bytes) }
        if let address = ipv4(host) { return isPublicIPv4(address) }
        if host.contains(":") || looksNumeric(host) { return false } // Unparsable address: refuse.
        return isPublicName(host)
    }

    /// One spelling per host, so `0x7f.1` and `127.0.0.1` compare equal.
    public static func canonical(_ host: String?) -> String? {
        guard let host = normalized(host) else { return nil }
        if let bytes = ipv6(host) { return bytes.map { String($0, radix: 16) }.joined(separator: ":") }
        if let address = ipv4(host) { return dotted(address) }
        return host
    }

    // MARK: Names

    /// Names that only resolve on this Mac or the local network.
    private static let localSuffixes = ["localhost", "local", "home.arpa", "internal", "lan", "intranet", "corp", "home", "localdomain"]

    private static func isPublicName(_ host: String) -> Bool {
        // A single label ("router") is looked up through the local search domains.
        guard host.contains(".") else { return false }
        return !localSuffixes.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func normalized(_ host: String?) -> String? {
        guard var host = host?.lowercased() else { return nil }
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        while host.hasSuffix(".") { host.removeLast() }
        return host.isEmpty ? nil : host
    }

    /// The last label is a number, so a URL parser treats the host as an IPv4 address.
    private static func looksNumeric(_ host: String) -> Bool {
        guard let last = host.split(separator: ".").last else { return false }
        let label = last.hasPrefix("0x") ? last.dropFirst(2) : last
        return !label.isEmpty && label.allSatisfy { $0.isASCII && $0.isHexDigit } && (last.hasPrefix("0x") || label.allSatisfy(\.isNumber))
    }

    // MARK: IPv4

    /// Parses IPv4 the way `inet_aton` and URL parsers do: one to four parts, each decimal,
    /// octal (leading 0) or hex (leading 0x); the last part fills the remaining bytes.
    static func ipv4(_ host: String) -> UInt32? {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(labels.count) else { return nil }
        var parts: [UInt64] = []
        for label in labels {
            guard let number = number(label) else { return nil }
            parts.append(number)
        }
        guard let last = parts.popLast(), parts.allSatisfy({ $0 <= 255 }) else { return nil }
        guard last < (UInt64(1) << (8 * (4 - parts.count))) else { return nil }
        var value = last
        for (index, part) in parts.enumerated() { value |= part << (8 * (3 - index)) }
        return UInt32(value)
    }

    private static func number(_ label: Substring) -> UInt64? {
        guard !label.isEmpty, label.allSatisfy(\.isASCII) else { return nil }
        if label.hasPrefix("0x") || label.hasPrefix("0X") {
            let digits = label.dropFirst(2)
            guard digits.allSatisfy(\.isHexDigit) else { return nil }
            return digits.isEmpty ? 0 : UInt64(digits, radix: 16)
        }
        guard label.allSatisfy(\.isNumber) else { return nil }
        if label.count > 1, label.hasPrefix("0") { return UInt64(label.dropFirst(), radix: 8) }
        return UInt64(label, radix: 10)
    }

    private struct IPv4Block {
        let prefix: UInt32
        let bits: UInt32
        func contains(_ address: UInt32) -> Bool {
            let mask: UInt32 = bits == 0 ? 0 : ~UInt32(0) << (32 - bits)
            return address & mask == prefix & mask
        }
    }

    /// This network, private, shared (CGNAT), loopback, link-local, protocol assignments,
    /// documentation, benchmarking, multicast, reserved and broadcast.
    private static let nonPublicIPv4: [IPv4Block] = [
        IPv4Block(prefix: 0x0000_0000, bits: 8), IPv4Block(prefix: 0x0A00_0000, bits: 8),
        IPv4Block(prefix: 0x6440_0000, bits: 10), IPv4Block(prefix: 0x7F00_0000, bits: 8),
        IPv4Block(prefix: 0xA9FE_0000, bits: 16), IPv4Block(prefix: 0xAC10_0000, bits: 12),
        IPv4Block(prefix: 0xC000_0000, bits: 24), IPv4Block(prefix: 0xC000_0200, bits: 24),
        IPv4Block(prefix: 0xC0A8_0000, bits: 16), IPv4Block(prefix: 0xC612_0000, bits: 15),
        IPv4Block(prefix: 0xC633_6400, bits: 24), IPv4Block(prefix: 0xCB00_7100, bits: 24),
        IPv4Block(prefix: 0xE000_0000, bits: 4), IPv4Block(prefix: 0xF000_0000, bits: 4),
    ]

    static func isPublicIPv4(_ address: UInt32) -> Bool {
        !nonPublicIPv4.contains { $0.contains(address) }
    }

    private static func dotted(_ address: UInt32) -> String {
        [24, 16, 8, 0].map { String((address >> UInt32($0)) & 0xFF) }.joined(separator: ".")
    }

    // MARK: IPv6

    /// Parses an IPv6 address (no brackets, no zone) into 16 bytes.
    static func ipv6(_ host: String) -> [UInt8]? {
        guard host.contains(":") else { return nil }
        let halves = host.components(separatedBy: "::")
        guard halves.count <= 2 else { return nil }
        var groups: [UInt16]
        if halves.count == 2 {
            guard let head = groupList(halves[0], allowsIPv4: false), let tail = groupList(halves[1], allowsIPv4: true),
                  head.count + tail.count <= 7 else { return nil }
            groups = head + Array(repeating: 0, count: 8 - head.count - tail.count) + tail
        } else {
            guard let all = groupList(host, allowsIPv4: true), all.count == 8 else { return nil }
            groups = all
        }
        return groups.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xFF)] }
    }

    private static func groupList(_ text: String, allowsIPv4: Bool) -> [UInt16]? {
        guard !text.isEmpty else { return [] }
        var pieces = text.split(separator: ":", omittingEmptySubsequences: false)
        var tail: [UInt16] = []
        if allowsIPv4, let last = pieces.last, last.contains(".") {
            guard let address = dottedQuad(last) else { return nil }
            tail = [UInt16(address >> 16), UInt16(address & 0xFFFF)]
            pieces.removeLast()
        }
        var groups: [UInt16] = []
        for piece in pieces {
            guard (1...4).contains(piece.count), piece.allSatisfy({ $0.isASCII && $0.isHexDigit }),
                  let group = UInt16(piece, radix: 16) else { return nil }
            groups.append(group)
        }
        return groups + tail
    }

    /// Strict a.b.c.d, the only IPv4 form allowed inside IPv6.
    private static func dottedQuad(_ text: Substring) -> UInt32? {
        let labels = text.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count == 4 else { return nil }
        var value: UInt32 = 0
        for label in labels {
            guard (1...3).contains(label.count), label.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let byte = UInt32(label), byte <= 255 else { return nil }
            value = value << 8 | byte
        }
        return value
    }

    static func isPublicIPv6(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == 16 else { return false }
        func embeddedIPv4(at start: Int) -> UInt32 {
            bytes[start..<start + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        }
        let zeroPrefix = bytes[0..<10].allSatisfy { $0 == 0 }
        // ::, ::1 and ::a.b.c.d (IPv4-compatible), and ::ffff:a.b.c.d (IPv4-mapped).
        if zeroPrefix, bytes[10] == bytes[11], bytes[10] == 0 || bytes[10] == 0xFF {
            return isPublicIPv4(embeddedIPv4(at: 12))
        }
        // NAT64 64:ff9b::/96 carries an IPv4 address; 64:ff9b:1::/48 is for local use.
        if bytes[0..<4] == [0x00, 0x64, 0xFF, 0x9B] {
            return bytes[4..<12].allSatisfy { $0 == 0 } && isPublicIPv4(embeddedIPv4(at: 12))
        }
        // 6to4 2002::/16 carries an IPv4 address.
        if bytes[0] == 0x20, bytes[1] == 0x02 { return isPublicIPv4(embeddedIPv4(at: 2)) }
        if bytes[0] & 0xFE == 0xFC { return false } // Unique local fc00::/7.
        if bytes[0] == 0xFE, bytes[1] & 0x80 == 0x80 { return false } // Link-local fe80::/10, site-local fec0::/10.
        if bytes[0] == 0xFF { return false } // Multicast.
        if bytes[0..<4] == [0x20, 0x01, 0x0D, 0xB8] { return false } // Documentation.
        if bytes[0..<4] == [0x20, 0x01, 0x00, 0x00] { return false } // Teredo hides an IPv4 address.
        if bytes[0..<2] == [0x01, 0x00], bytes[2..<8].allSatisfy({ $0 == 0 }) { return false } // Discard 100::/64.
        return true
    }
}

/// Which site icons Koru may download. Icons come from the page, so a page could point them at a
/// router, a printer or a server on this Mac and make Koru send requests there for it. Icons may
/// only come from public addresses, unless the page itself is on that same local server (a
/// router's page may show its own icon). Applies to every redirect too.
public enum FaviconFetchPolicy {
    public static func allows(_ iconURL: URL, forPage pageURL: URL?) -> Bool {
        guard let scheme = iconURL.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = iconURL.host, !host.isEmpty else { return false }
        if NetworkAddress.isPublic(host) { return true }
        guard let pageURL else { return false }
        return sameOrigin(iconURL, pageURL)
    }

    static func sameOrigin(_ first: URL, _ second: URL) -> Bool {
        guard let scheme = first.scheme?.lowercased(), scheme == second.scheme?.lowercased(),
              let host = NetworkAddress.canonical(first.host), host == NetworkAddress.canonical(second.host) else { return false }
        return port(of: first) == port(of: second)
    }

    private static func port(of url: URL) -> Int? {
        url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
    }
}
