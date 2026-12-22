import BrowserCore
import Foundation

/// Live state of a page, published to the UI.
public struct PageState: Equatable, Sendable {
    public var url: URL?
    public var title: String = ""
    public var isLoading = false
    public var progress: Double = 0
    public var canGoBack = false
    public var canGoForward = false
    /// The page's own icon, once it finished loading.
    public var iconURL: URL?
    /// Everything on the page came over HTTPS.
    public var hasOnlySecureContent = false
    /// The last load was refused because of the site's certificate.
    public var certificateProblem: CertificateProblem?
    /// The address that was refused, when `certificateProblem` is set.
    public var certificateProblemURL: URL?
    /// The page on screen came over a certificate you accepted with Visit Anyway.
    public var certificateBypassed = false

    /// How safe the connection is, for the lock in the address pill.
    public var security: ConnectionSecurity {
        ConnectionSecurity.evaluate(url: certificateProblemURL ?? url, hasOnlySecureContent: hasOnlySecureContent,
                                    certificateProblem: certificateProblem, certificateBypassed: certificateBypassed)
    }
    /// Set while Koru shows its own error page instead of the page: `PageFailure.identifier`.
    public var failure: String?
    /// The page is playing something you can hear (muted videos don't count).
    public var isPlayingSound = false
    /// The tab was muted: whatever it plays, you don't hear it.
    public var isMuted = false
    /// The page's `theme-color`, if it names one.
    public var themeColor: PageColor?
    /// The page opened an `alert()`, `confirm()` or `prompt()` while its tab was off screen. It
    /// waits, with a dot on the tab, until you go back to the tab.
    public var hasWaitingDialog = false
}
