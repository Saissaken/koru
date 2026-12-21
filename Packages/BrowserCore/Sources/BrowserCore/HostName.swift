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
}
