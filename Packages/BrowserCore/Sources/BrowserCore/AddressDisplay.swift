import Foundation

/// What the address pill shows for a page: the site, written so a page can't pass for another.
/// - Hosts in other scripts are shown as punycode (`xn--pple-43d.com`, not a Cyrillic "аpple.com").
/// - A port other than the scheme's default stays visible: `bank.com:8443` is not `bank.com`.
/// - `blob:` pages show the site that made them; `data:` pages show only "data:", because the
///   rest of the address is whatever the page's author wrote.
/// The pill truncates from the start, so the end of the host (the part a site can't choose) stays visible.
public enum AddressDisplay {
    public static func text(for url: URL) -> String {
        let scheme = url.scheme?.lowercased() ?? ""
        switch scheme {
        case "data", "javascript":
            return scheme + ":"
        case "blob":
            let inner = String(url.absoluteString.dropFirst("blob:".count))
            guard let origin = URL(string: inner), origin.host?.isEmpty == false else { return "blob:" }
            return text(for: origin)
        default:
            break
        }
        guard let rawHost = url.host, !rawHost.isEmpty else { return url.absoluteString }
        var host = asciiHost(rawHost)
        if host.hasPrefix("www."), host.dropFirst(4).contains(".") { host = String(host.dropFirst(4)) }
        if host.contains(":") { host = "[\(host)]" } // IPv6
        if let port = url.port, port != defaultPort(scheme) { host += ":\(port)" }
        return host
    }

    /// The host in ASCII: lowercased, without a trailing dot, every label with letters outside
    /// ASCII written as punycode. Hosts WebKit hands over are already ASCII; addresses Koru
    /// builds itself may not be.
    public static func asciiHost(_ host: String) -> String {
        var host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        while host.hasSuffix(".") { host.removeLast() }
        guard host.unicodeScalars.contains(where: { !$0.isASCII }) else { return host }
        return host.split(separator: ".", omittingEmptySubsequences: false).map { label in
            let label = String(label)
            guard label.unicodeScalars.contains(where: { !$0.isASCII }) else { return label }
            return Punycode.encode(label).map { "xn--" + $0 } ?? label.unicodeScalars.map { $0.isASCII ? String($0) : "?" }.joined()
        }.joined(separator: ".")
    }

    private static func defaultPort(_ scheme: String) -> Int? {
        switch scheme {
        case "http", "ws": 80
        case "https", "wss": 443
        case "ftp": 21
        default: nil
        }
    }
}

/// RFC 3492 punycode, the encoding of internationalized host labels (without the `xn--` prefix).
public enum Punycode {
    private static let base = 36, tMin = 1, tMax = 26, skew = 38, damp = 700, initialBias = 72, initialN = 128

    /// nil for labels too long to be a host label, so the arithmetic can't overflow.
    public static func encode(_ label: String) -> String? {
        let input = label.unicodeScalars.map { Int($0.value) }
        guard input.count <= 256 else { return nil }
        var output = ""
        output.unicodeScalars.append(contentsOf: label.unicodeScalars.filter(\.isASCII))
        let basicCount = output.unicodeScalars.count
        var handled = basicCount
        if basicCount > 0 { output.append("-") }
        var n = initialN, delta = 0, bias = initialBias
        while handled < input.count {
            guard let next = input.filter({ $0 >= n }).min() else { return nil }
            delta += (next - n) * (handled + 1)
            n = next
            for code in input {
                if code < n { delta += 1 }
                guard code == n else { continue }
                var remainder = delta
                var k = base
                while true {
                    let threshold = k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias)
                    if remainder < threshold { break }
                    output.append(digit(threshold + (remainder - threshold) % (base - threshold)))
                    remainder = (remainder - threshold) / (base - threshold)
                    k += base
                }
                output.append(digit(remainder))
                bias = adapt(delta, points: handled + 1, first: handled == basicCount)
                delta = 0
                handled += 1
            }
            delta += 1
            n += 1
        }
        return output
    }

    private static func adapt(_ delta: Int, points: Int, first: Bool) -> Int {
        var delta = first ? delta / damp : delta / 2
        delta += delta / points
        var k = 0
        while delta > ((base - tMin) * tMax) / 2 {
            delta /= base - tMin
            k += base
        }
        return k + (base - tMin + 1) * delta / (delta + skew)
    }

    private static func digit(_ value: Int) -> Character {
        let scalar = value < 26 ? UInt8(ascii: "a") + UInt8(value) : UInt8(ascii: "0") + UInt8(value - 26)
        return Character(UnicodeScalar(scalar))
    }
}
