import Foundation

/// How Koru drops "www." from a host, in one place: favorites, history, the address bar, the
/// command bar, favicons and site rules all use it, so a site is the same site everywhere.
public enum HostName {
    /// The host without a leading "www.", like "example.com" for "www.example.com" (any case).
    /// Only a leading "www." goes, never one inside the host, and it stays when nothing with a dot
    /// would be left ("www.com"), so a host never shrinks to a bare top-level name.
    public static func withoutWWW(_ host: String) -> String {
        guard host.count > 4, host.prefix(4).lowercased() == "www." else { return host }
        let rest = host.dropFirst(4)
        return rest.contains(".") ? String(rest) : host
    }

    /// A lowercase ASCII host like `ads.example.com`; nil for wildcards like `google.*`, IPs with ports, etc.
    @inlinable
    public static func plainDomain(_ text: Substring) -> String? {
        let domain = text.lowercased()
        guard !domain.isEmpty, !domain.hasPrefix("."), !domain.hasSuffix("."), !domain.hasPrefix("-"), !domain.contains("..") else { return nil }
        guard domain.utf8.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2E || $0 == 0x2D }) else { return nil }
        return domain
    }
}
