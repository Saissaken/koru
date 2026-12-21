#if DEBUG
import BrowserCore
import Foundation
import WebEngine

extension SmokeTest {
    /// Fingerprinting protection: off by default, `settings.fingerprintingProtection` turns it on for
    /// the next page, WebKit reads the private policy back with both bits set, and off clears them.
    /// On a macOS whose WebKit lacks the policy, the setting still changes and pages say nil.
    static func checkFingerprinting(model: BrowserModel) async throws {
        say("Fingerprinting protection")
        let wasOn = model.settings.protectsFromFingerprinting
        try await model.run(CommandInvocation(.settingsFingerprintingProtection, ["enabled": .boolean(false)]))
        try expect(!WebEngine.protectsFromFingerprinting, "settings.fingerprintingProtection off reaches WebKit's setting")
        let offered = WebEngine.offersFingerprintingProtection
        say("this WebKit \(offered ? "has" : "lacks") _networkConnectionIntegrityPolicy")
        let expectedOff: Bool? = offered ? false : nil
        let expectedOn: Bool? = offered ? true : nil

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("https://example.com/?fp=off"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab for the fingerprinting check") }
        let page = model.page(for: tab)
        try await waitUntil("example.com loads without the protection") { page.state.url?.query == "fp=off" && !page.state.isLoading }
        try expect(page.hasFingerprintingProtection == expectedOff,
                   "a page loads without the protection when it's off (\(String(describing: page.hasFingerprintingProtection)))")
        let canvasOff = await page.pageValue(canvasProbe)

        try await model.run(CommandInvocation(.settingsFingerprintingProtection))
        try expect(model.settings.protectsFromFingerprinting && WebEngine.protectsFromFingerprinting, "running it again turns it on")
        _ = await page.pageValue("location.href = 'https://example.com/?fp=on'; return 'ok'")
        try await waitUntil("example.com loads with the protection") { page.state.url?.query == "fp=on" && !page.state.isLoading }
        try expect(page.hasFingerprintingProtection == expectedOn,
                   "the next page gets the protection, read back from WebKit (\(String(describing: page.hasFingerprintingProtection)))")
        let canvasOn = await page.pageValue(canvasProbe)
        // Noise is WebKit's to decide (per site, per drawing): reported, not required.
        say("canvas readout \(canvasOn == canvasOff ? "is the same" : "differs") with the protection on")

        try await model.run(CommandInvocation(.settingsFingerprintingProtection, ["enabled": .boolean(wasOn)]))
        try expect(model.settings.protectsFromFingerprinting == wasOn, "the setting is back as it was")
        model.close(tab)
    }

    /// A small drawing read back as a data URL: what fingerprinting scripts hash.
    private static let canvasProbe = """
        const c = document.createElement('canvas'); c.width = 64; c.height = 16;
        const g = c.getContext('2d'); g.fillStyle = '#f60'; g.fillRect(0, 0, 64, 16);
        g.fillStyle = '#069'; g.font = '11px Arial'; g.fillText('Koru fp', 2, 12);
        return c.toDataURL()
        """
}
#endif
