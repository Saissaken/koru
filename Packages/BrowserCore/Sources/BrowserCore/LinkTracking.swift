import Foundation

/// Removes tracking parameters from addresses before a page loads: the click ids ad networks and
/// mail tools add (`fbclid`, `gclid`, `msclkid`...) and campaign tags (`utm_*`). They tell a site,
/// and the ad network behind it, where you came from; the page works the same without them.
/// The lists follow Brave's and Firefox's query stripping, plus `utm_*`.
public enum LinkTracking {
    /// Parameter names removed wherever they appear, compared without case.
    public static let parameters: Set<String> = [
        // Ad click ids
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "twclid", "ttclid",
        "li_fat_id", "rb_clickid", "wickedid", "epik", "igshid", "srsltid",
        // Mail and marketing tools
        "mc_eid", "mkt_tok", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsctatracking",
        "oly_anon_id", "oly_enc_id", "vero_id", "vero_conv", "ml_subscriber", "ml_subscriber_hash",
        "_openstat", "__s", "_gl",
    ]

    /// Prefixes of parameter names removed, like `utm_source` and `utm_campaign`.
    public static let prefixes = ["utm_"]

    /// Whether a query parameter is only there to track.
    public static func isTracking(_ name: String) -> Bool {
        let name = name.lowercased()
        return parameters.contains(name) || prefixes.contains { name.hasPrefix($0) }
    }

    /// The address without its tracking parameters, or nil when it has none (or isn't a web address).
    /// Everything else stays exactly as it was, encoding and fragment included.
    public static func stripped(_ url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = parts.percentEncodedQueryItems, !items.isEmpty else { return nil }
        let kept = items.filter { !isTracking($0.name.removingPercentEncoding ?? $0.name) }
        guard kept.count < items.count else { return nil }
        // The empty pieces of "&&" go too: kept alone they'd leave "?", which reads back as no parameters.
        let rest = kept.filter { !$0.name.isEmpty || $0.value != nil }
        parts.percentEncodedQueryItems = rest.isEmpty ? nil : rest
        return parts.url
    }

    /// The address without its tracking parameters, unless its site is set to keep them
    /// (`site.cleanLinks`): `decision` gives the site's `.cleanLinks` choice. Nil when nothing changes.
    public static func stripped(_ url: URL, decision: (_ site: String) -> PermissionDecision) -> URL? {
        guard let site = SitePermissionStore.site(of: url), SitePolicy.cleansLinks(decision(site)) else { return nil }
        return stripped(url)
    }
}
