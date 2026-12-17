import BrowserCore
import Foundation
import WebKit

/// WebKit's Advanced Tracking and Fingerprinting Protection, from Settings › Privacy
/// (`settings.fingerprintingProtection`). Private in WKWebView, so it's set by selector, like
/// the site policies, and skipped when this WebKit doesn't have it. See `FingerprintingProtection`.
extension WebEngine {
    /// Sets the protection on a page about to load, as the setting says. Other bits of WebKit's
    /// policy stay as they were. Returns the policy WebKit reads back, nil when it has none.
    @discardableResult
    static func applyFingerprintingProtection(to preferences: WKWebpagePreferences) -> UInt? {
        guard let current = privacyPolicy(of: preferences) else { return nil }
        let wanted = FingerprintingProtection.policy(from: current, enabled: protectsFromFingerprinting)
        if wanted != current {
            let selector = NSSelectorFromString(FingerprintingProtection.setter)
            typealias Setter = @convention(c) (AnyObject, Selector, UInt) -> Void
            unsafeBitCast(preferences.method(for: selector), to: Setter.self)(preferences, selector, wanted)
        }
        return privacyPolicy(of: preferences)
    }

    /// `_networkConnectionIntegrityPolicy` of these preferences: nil when this WebKit lacks the
    /// getter or the setter.
    static func privacyPolicy(of preferences: WKWebpagePreferences) -> UInt? {
        let getter = NSSelectorFromString(FingerprintingProtection.getter)
        guard preferences.responds(to: getter), preferences.responds(to: NSSelectorFromString(FingerprintingProtection.setter)) else { return nil }
        typealias Getter = @convention(c) (AnyObject, Selector) -> UInt
        return unsafeBitCast(preferences.method(for: getter), to: Getter.self)(preferences, getter)
    }

    /// Whether this macOS's WebKit takes the protection, for Settings and the smoke test.
    public static var offersFingerprintingProtection: Bool {
        privacyPolicy(of: WKWebpagePreferences()) != nil
    }
}

extension PageController {
    /// Whether the page now loading or shown got fingerprinting protection, as WebKit read it back
    /// when its load started. Nil before a load, or when this WebKit lacks the protection.
    public var hasFingerprintingProtection: Bool? {
        lastPrivacyPolicy.map(FingerprintingProtection.isOn)
    }
}
