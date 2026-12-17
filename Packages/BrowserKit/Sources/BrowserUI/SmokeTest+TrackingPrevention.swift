#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebKit

/// WebKit's tracking prevention (third-party cookie blocking, storage partitioning, bounce
/// tracking) is on in the data store pages really use. It is on only because Info.plist lacks
/// `NSCrossWebsiteTrackingUsageDescription` (privacy-check.py fails on it); this reads the result
/// in the running app (PRIVACY_AUDIT.md, PA-10). WebKit says so only through SPI, checked before use.
extension SmokeTest {
    static func checkTrackingPrevention(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the tracking prevention check") }
        let store = model.page(for: tab).webView.configuration.websiteDataStore
        let enabled = trackingPreventionEnabled(store)
        say("  · tracking prevention: \(enabled.map { String($0) } ?? "not readable in this WebKit")")
        try expect(enabled == true, "tracking prevention is on in the profile's data store (\(enabled.map { String($0) } ?? "not readable"))")
        let ephemeral = trackingPreventionEnabled(WKWebsiteDataStore.nonPersistent())
        try expect(ephemeral == true, "tracking prevention is on in a private data store (\(ephemeral.map { String($0) } ?? "not readable"))")
        model.close(tab)
    }

    /// Nil when this WebKit has neither name for the setting.
    private static func trackingPreventionEnabled(_ store: WKWebsiteDataStore) -> Bool? {
        for name in ["_resourceLoadStatisticsEnabled", "_trackingPreventionEnabled"]
        where store.responds(to: NSSelectorFromString(name)) {
            return (store.value(forKey: name) as? NSNumber)?.boolValue
        }
        return nil
    }
}
#endif
