import BrowserCore
import WebKit

/// Pop-ups and autoplay per site, from Settings › Websites or `permissions.set`.
///
/// WebKit applies both per page load through its website policies, the ones Safari's own Websites
/// settings use. They are private in WKWebView, so they're set by selector, like the 60 fps
/// feature, and skipped when this WebKit doesn't have them. A new choice counts from the next load.
extension PageController {
    /// Sets the rules of the page about to load at `url` (main frame only).
    func applySitePolicies(to preferences: WKWebpagePreferences, for url: URL?) {
        let site = SitePermissionStore.site(of: url)
        func choice(_ permission: SitePermission) -> PermissionDecision {
            guard let site else { return .ask }
            return siteDecision?(permission, site) ?? .ask
        }
        Self.set(SitePolicy.autoplay(choice(.autoplay)).rawValue, selector: Self.autoplaySetter, on: preferences)
        Self.set(SitePolicy.popUps(choice(.popups)).rawValue, selector: Self.popUpSetter, on: preferences)
    }

    /// Whether the page may open the new window it asked for. A site set to Block opens none,
    /// even right after a click; WebKit itself already drops the ones without a click.
    func mayOpenWindow(for navigationAction: WKNavigationAction) -> Bool {
        let choice = SitePermissionStore.site(of: webView.url).map { siteDecision?(.popups, $0) ?? .ask } ?? .ask
        return SitePolicy.opensWindow(choice, clickedLink: navigationAction.navigationType == .linkActivated)
    }

    /// Whether this WebKit takes autoplay and pop-up rules per page, for the smoke test.
    public static var appliesSitePolicies: Bool {
        let preferences = WKWebpagePreferences()
        return [autoplaySetter, popUpSetter].allSatisfy { preferences.responds(to: NSSelectorFromString($0)) }
    }

    /// `_WKWebsiteAutoplayPolicy` and `_WKWebsitePopUpPolicy`, both NSInteger enums.
    private static let autoplaySetter = "_setAutoplayPolicy:"
    private static let popUpSetter = "_setPopUpPolicy:"

    private static func set(_ value: Int, selector name: String, on preferences: WKWebpagePreferences) {
        let selector = NSSelectorFromString(name)
        guard preferences.responds(to: selector) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Int) -> Void
        unsafeBitCast(preferences.method(for: selector), to: Setter.self)(preferences, selector, value)
    }
}
