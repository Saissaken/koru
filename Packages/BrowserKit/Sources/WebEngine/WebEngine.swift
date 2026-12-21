import BrowserCore
import Foundation
import WebKit

/// Builds web view configurations. One place for engine-wide defaults.
@MainActor
public enum WebEngine {
    /// The Safari of this Mac: read from Safari itself when the sandbox allows, else from the macOS version.
    /// Sites and DRM players (FairPlay) treat Koru like this Safari, and see it as up to date.
    public static let safariVersion: String = UserAgent.safariVersion(
        macOS: ProcessInfo.processInfo.operatingSystemVersion,
        installed: Bundle(url: URL(fileURLWithPath: "/Applications/Safari.app"))?
            .object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    )

    /// Present as Safari so sites (and DRM players) treat us like Safari.
    public static var applicationNameForUserAgent: String { UserAgent.safariApplicationName(version: safariVersion) }

    /// Which browser to present as, overall and per site. The model keeps it in step with Settings.
    public static var userAgentRules = UserAgentRules()
    /// Try `http://` addresses over HTTPS first. Mirrors the setting.
    public static var upgradesToHTTPS = true
    /// WebKit's fingerprinting protection on pages that start loading. Mirrors the setting.
    public static var protectsFromFingerprinting = false
    /// Sites whose HTTPS failed: they load over HTTP until Koru quits. Private windows keep their own.
    static var httpFallbackHosts: Set<String> = []
    static var privateHTTPFallbackHosts: Set<String> = []
    /// Develop › Disable Caches (`dev.disableCaches`): every page loads fresh, until Koru quits.
    public static var cachesDisabled = false
    /// What Empty Caches and Disable Caches remove. Cookies and site data stay.
    public static let cacheTypes: Set<String> = [
        WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeFetchCache, WKWebsiteDataTypeOfflineWebApplicationCache,
    ]

    /// Forgets which sites a private window found without HTTPS. Called when it closes.
    public static func forgetPrivateHTTPFallbacks() { privateHTTPFallbackHosts = [] }

    /// The user agent for a page address. nil means WebKit's own, which is Safari's.
    public static func customUserAgent(for url: URL?) -> String? {
        let identity = userAgentRules.identity(for: url)
        return identity == .safari ? nil : UserAgent.string(for: identity, safariVersion: safariVersion)
    }

    /// The user agent sites see for an address, for Settings and agents.
    public static func userAgent(for url: URL?) -> String {
        UserAgent.string(for: userAgentRules.identity(for: url), safariVersion: safariVersion)
    }

    /// `forAgents`: the page runs at full speed while it isn't on screen. WebKit otherwise
    /// throttles web views outside a window, so agents' background tabs load and settle slowly.
    /// Your own tabs keep the default, to save battery. Popups inherit it from their opener.
    public static func makeConfiguration(dataStore: WKWebsiteDataStore, userContentController: WKUserContentController, forAgents: Bool = false) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        configuration.userContentController = userContentController
        configuration.applicationNameForUserAgent = applicationNameForUserAgent
        configuration.allowsAirPlayForMediaPlayback = true
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.preferences.isFraudulentWebsiteWarningEnabled = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        // "Inspect Element" in the page's context menu. WebKit has no public switch for it on macOS;
        // the preference key is the one Safari's Develop menu turns on. Guarded so a missing key is ignored.
        if configuration.preferences.responds(to: NSSelectorFromString("_setDeveloperExtrasEnabled:")), !PageScriptSkips.skips("developer-extras") {
            configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")
        }
        enableGlobalPrivacyControl(configuration.defaultWebpagePreferences)
        applyFingerprintingProtection(to: configuration.defaultWebpagePreferences)
        if !PageScriptSkips.skips("near-60fps") { preferRenderingNear60FPS(configuration.preferences) }
        if forAgents { configuration.preferences.inactiveSchedulingPolicy = WKPreferences.InactiveSchedulingPolicy.none }
        return configuration
    }

    /// Global Privacy Control: `Sec-GPC: 1` and `navigator.globalPrivacyControl`, telling sites not to
    /// sell or share your data (a legal opt-out in California and Colorado). WebKit has the switch from
    /// macOS 27; set by name so the app builds and runs on older SDKs, where it does nothing.
    static func enableGlobalPrivacyControl(_ preferences: WKWebpagePreferences) {
        guard preferences.responds(to: NSSelectorFromString("setGlobalPrivacyControlEnabled:")) else { return }
        preferences.setValue(true, forKey: "globalPrivacyControlEnabled")
    }

    /// WebKit's feature that draws pages (layout, paint, requestAnimationFrame) about 60 times a
    /// second even on 120 Hz displays. Scrolling stays at 120 Hz in the app's process; a heavy
    /// page does half the main-thread work and uses less battery. Safari has it on; it's private
    /// in WKWebView, so it's set by name and skipped when this WebKit doesn't have it.
    static let renderingNear60FPSKey = "PreferPageRenderingUpdatesNear60FPSEnabled"

    static func preferRenderingNear60FPS(_ preferences: WKPreferences) {
        guard let feature = renderingNear60FPSFeature else { return }
        let selector = NSSelectorFromString("_setEnabled:forFeature:")
        guard preferences.responds(to: selector) else { return }
        typealias SetEnabled = @convention(c) (AnyObject, Selector, Bool, AnyObject) -> Void
        unsafeBitCast(preferences.method(for: selector), to: SetEnabled.self)(preferences, selector, true, feature)
    }

    /// Whether pages of this configuration draw near 60 fps: nil when this WebKit has no such feature.
    /// For the smoke test.
    public static func rendersNear60FPS(_ preferences: WKPreferences) -> Bool? {
        guard let feature = renderingNear60FPSFeature else { return nil }
        let selector = NSSelectorFromString("_isEnabledForFeature:")
        guard preferences.responds(to: selector) else { return nil }
        typealias IsEnabled = @convention(c) (AnyObject, Selector, AnyObject) -> Bool
        return unsafeBitCast(preferences.method(for: selector), to: IsEnabled.self)(preferences, selector, feature)
    }

    private static let renderingNear60FPSFeature: AnyObject? = {
        let type: AnyObject = WKPreferences.self
        let selector = NSSelectorFromString("_features")
        guard type.responds(to: selector), let features = type.perform(selector)?.takeUnretainedValue() as? [NSObject] else { return nil }
        return features.first { ($0.value(forKey: "key") as? String) == renderingNear60FPSKey }
    }()

    /// Whether this macOS sends Global Privacy Control, for Settings and the smoke test.
    public static var sendsGlobalPrivacyControl: Bool {
        WKWebpagePreferences().responds(to: NSSelectorFromString("setGlobalPrivacyControlEnabled:"))
    }
}
