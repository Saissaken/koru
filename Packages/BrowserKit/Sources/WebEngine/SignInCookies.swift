import Foundation
import WebKit

/// Copies sign-in cookies between profiles' website data stores, for sites the user shares with
/// agents. Cookies go from one store to the other inside the app; only counts come back.
@MainActor
public enum SignInCookies {
    /// Makes `target` hold, for every cookie domain `source(domain)` names a profile for, the same
    /// cookies as that profile's store in `sources`: copies them and deletes ones the source no
    /// longer has (signed out, expired). Cookies whose domain isn't shared are left alone.
    public static func sync(
        from sources: [UUID: WKWebsiteDataStore], to target: WKWebsiteDataStore,
        source: (String) -> UUID?, now: Date = Date()
    ) async -> (copied: Int, removed: Int) {
        var copies: [HTTPCookie] = []
        for (profileID, store) in sources {
            for cookie in await store.httpCookieStore.allCookies() where source(cookie.domain) == profileID {
                if let expires = cookie.expiresDate, expires <= now { continue }
                copies.append(cookie)
            }
        }
        let kept = Set(copies.map(key))
        var removed = 0
        for cookie in await target.httpCookieStore.allCookies() where source(cookie.domain) != nil && !kept.contains(key(cookie)) {
            await target.httpCookieStore.deleteCookie(cookie)
            removed += 1
        }
        for cookie in copies { await target.httpCookieStore.setCookie(cookie) }
        return (copies.count, removed)
    }

    /// Deletes the cookies whose domain `matches` accepts. Returns how many.
    @discardableResult
    public static func remove(from store: WKWebsiteDataStore, where matches: (String) -> Bool) async -> Int {
        var removed = 0
        for cookie in await store.httpCookieStore.allCookies() where matches(cookie.domain) {
            await store.httpCookieStore.deleteCookie(cookie)
            removed += 1
        }
        return removed
    }

    /// A cookie's identity: the same name, domain and path is the same cookie.
    private static func key(_ cookie: HTTPCookie) -> String {
        "\(cookie.name)\u{0}\(cookie.domain.lowercased())\u{0}\(cookie.path)"
    }
}
