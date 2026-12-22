/// WebKit's Advanced Tracking and Fingerprinting Protection, the one Safari turns on in private
/// browsing: canvas and audio readings get a little noise per site, and some other readings that
/// tell Macs apart are made the same for everyone.
///
/// WKWebView has it only as private API on `WKWebpagePreferences`: the `_networkConnectionIntegrityPolicy`
/// option set (`_WKWebsiteNetworkConnectionIntegrityPolicy`, macOS 13.3 and later). Its bits keep
/// their old names; WebKit maps them to its `AdvancedPrivacyProtections`:
/// `Enabled` (1 << 0) is `BaselineProtections` and `EnhancedTelemetry` (1 << 6, macOS 14 and later)
/// is `FingerprintingProtections`. See WebKit's `WKWebpagePreferencesPrivate.h` and
/// `WKWebpagePreferences.mm`.
///
/// Off by default: noise in canvas and audio can break drawing apps, captchas and some sign-ins.
public enum FingerprintingProtection {
    /// The getter and setter WebKit answers to. Set by selector, so a WebKit without them is skipped.
    public static let getter = "_networkConnectionIntegrityPolicy"
    public static let setter = "_setNetworkConnectionIntegrityPolicy:"

    /// `_WKWebsiteNetworkConnectionIntegrityPolicyEnabled`: WebKit's baseline protections.
    public static let baseline: UInt = 1 << 0
    /// `_WKWebsiteNetworkConnectionIntegrityPolicyEnhancedTelemetry`: fingerprinting protections.
    public static let fingerprinting: UInt = 1 << 6
    /// Both, the bits Koru owns. Every other bit of the policy is left as WebKit had it.
    public static let bits: UInt = baseline | fingerprinting

    /// The policy to set on a page about to load, from the one it has.
    public static func policy(from current: UInt, enabled: Bool) -> UInt {
        enabled ? current | bits : current & ~bits
    }

    /// Whether a policy read back from WebKit has the protection on.
    public static func isOn(_ policy: UInt) -> Bool {
        policy & bits == bits
    }
}
