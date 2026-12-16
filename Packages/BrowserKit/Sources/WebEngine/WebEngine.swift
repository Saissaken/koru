import WebKit

/// Builds web view configurations. One place for engine-wide defaults.
@MainActor
public enum WebEngine {
    /// Present as Safari so sites (and DRM players) treat us like Safari.
    public static let applicationNameForUserAgent = "Version/18.4 Safari/605.1.15"

    public static func makeConfiguration(dataStore: WKWebsiteDataStore, userContentController: WKUserContentController) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        configuration.userContentController = userContentController
        configuration.applicationNameForUserAgent = applicationNameForUserAgent
        configuration.allowsAirPlayForMediaPlayback = true
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.preferences.isFraudulentWebsiteWarningEnabled = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        return configuration
    }
}
