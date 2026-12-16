import Foundation

/// Checks for what pages send to Koru's own message handlers in the page's script world
/// (notifications, console). Any script in the page can post to those handlers directly, with
/// any body, so nothing Koru's page-side script checks counts: these checks run in the app.
public enum PageBridge {
    /// The longest notification id a page may use. Koru's own script sends a UUID.
    public static let maxNotificationIDLength = 128

    /// Whether a page of this origin is a secure context, as the web standard defines it for
    /// origins: HTTPS, or HTTP on this Mac (`localhost`, `127.0.0.1`, `::1`). Notifications are
    /// for secure contexts only, so an HTTP page a network attacker can rewrite can't use them.
    public static func isSecureContext(scheme: String, host: String) -> Bool {
        switch scheme.lowercased() {
        case "https":
            return !host.isEmpty
        case "http":
            var host = host.lowercased()
            if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
            if host.hasSuffix(".") { host = String(host.dropLast()) }
            if host == "localhost" || host.hasSuffix(".localhost") || host == "::1" { return true }
            let parts = host.split(separator: ".", omittingEmptySubsequences: false)
            return parts.count == 4 && parts[0] == "127" && parts.allSatisfy { part in
                !part.isEmpty && part.count <= 3 && part.allSatisfy(\.isASCII) && UInt8(part) != nil
            }
        default:
            return false
        }
    }

    /// Text a page wrote, made safe to show in Koru's or macOS's own interface: no control,
    /// invisible formatting or direction characters (which could make a title read as another
    /// site's), line breaks only where `keepsLineBreaks`, at most `limit` characters.
    public static func displayText(_ text: String, limit: Int, keepsLineBreaks: Bool = false) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if scalar == "\n" || scalar == "\r" || scalar == "\u{2028}" || scalar == "\u{2029}" {
                scalars.append(keepsLineBreaks ? "\n" : " ")
                continue
            }
            // The joiner builds emoji like 👩‍💻; it can't reorder or hide text.
            if scalar == "\u{200D}" {
                scalars.append(scalar)
                continue
            }
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned:
                if scalar == "\t" { scalars.append(" ") }
            default:
                scalars.append(scalar)
            }
        }
        return String(String(scalars).prefix(max(0, limit)))
    }

    /// Whether a page's notification id may be used: not empty, not too long, nothing invisible.
    public static func isValidNotificationID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= maxNotificationIDLength && displayText(id, limit: maxNotificationIDLength) == id
    }

    /// The identifier macOS knows a site's notification by. It always starts with the site, so one
    /// site's id or tag can never name, replace or withdraw another site's notification (or a
    /// watched page's, which start with "watch "). A tag replaces the site's earlier one with it.
    public static func notificationIdentifier(site: String, tag: String, id: String) -> String {
        tag.isEmpty ? "page \(site) \(id)" : "tag \(site) \(tag)"
    }
}
