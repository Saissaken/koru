import Foundation

/// Clear site data when Koru quits: every profile's and container's cookies and website data go,
/// except the sites you keep. The app removes WebKit's data records; this decides which stay.
public enum SiteDataOnQuit {
    /// Whether a WebKit data record, named by its registrable domain ("google.com"), stays.
    /// WebKit keeps a whole domain together, so keeping "mail.google.com" keeps "google.com".
    public static func keeps(record name: String, sites: [String]) -> Bool {
        sites.contains { site in
            SharedSignIns.cookieDomain(name, isCoveredBy: site) || SharedSignIns.cookieDomain(site, isCoveredBy: name)
        }
    }
}

extension BrowserSettings {
    /// Keeps a typed site's data when Koru quits, or stops keeping it. Returns the site as stored
    /// ("https://www.GitHub.com/x" → "github.com"), or nil when the text isn't a site.
    @discardableResult
    public mutating func keepSiteOnQuit(_ text: String, keep: Bool) -> String? {
        guard let site = SharedSignIns.normalize(text) else { return nil }
        var sites = Set(sitesKeptOnQuit)
        if keep { sites.insert(site) } else { sites.remove(site) }
        sitesKeptOnQuit = sites.sorted()
        return site
    }

    /// Whether a typed site is kept now. False when the text isn't a site.
    public func keepsSiteOnQuit(_ text: String) -> Bool {
        SharedSignIns.normalize(text).map(sitesKeptOnQuit.contains) ?? false
    }
}
