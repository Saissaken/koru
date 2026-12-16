import BrowserCore
import Foundation
import WebKit

/// Puts cookies brought over from another browser into a profile's website data store,
/// so its sites stay signed in. Only counts come back, never values.
@MainActor
public enum ImportedCookieStore {
    /// Adds the cookies and returns how many sites they cover.
    @discardableResult
    public static func add(_ cookies: [ImportedCookie], to store: WKWebsiteDataStore) async -> Int {
        var sites = Set<String>()
        for cookie in cookies {
            guard let http = httpCookie(cookie) else { continue }
            await store.httpCookieStore.setCookie(http)
            sites.insert(cookie.site.lowercased())
        }
        return sites.count
    }

    static func httpCookie(_ cookie: ImportedCookie) -> HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .domain: cookie.domain,
            .path: cookie.path,
            .name: cookie.name,
            .value: cookie.value,
        ]
        if cookie.isSecure { properties[.secure] = "TRUE" }
        if cookie.isHTTPOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        if let expires = cookie.expires {
            properties[.expires] = expires
        } else {
            properties[.discard] = "TRUE"
        }
        switch cookie.sameSite {
        case .lax: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteLax.rawValue
        case .strict: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteStrict.rawValue
        default: break
        }
        return HTTPCookie(properties: properties)
    }
}
