#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// `app.reset` for real: fills Koru's own storage, asks for a reset, and opens another Koru to do it.
/// Only alone (`-SmokeOnly appReset`) and only on CI: on anyone's Mac it would erase their Koru.
extension SmokeTest {
    static func checkAppReset() async throws {
        guard ProcessInfo.processInfo.environment["CI"] != nil else {
            throw Failure(description: "appReset erases this Mac's Koru data, so it only runs on CI")
        }
        let files = FileManager.default
        let reset = AppResetFlow.reset
        try expect(reset.ownsLibrary && reset.library.path.contains("/Containers/"), "Koru saves in its own container")

        let profile = UUID()
        let tabs = reset.storage.appendingPathComponent("Profiles/\(profile.uuidString)/Session.json")
        let cached = reset.library.appendingPathComponent("Caches/KoruResetCheck")
        for file in [tabs, cached] {
            try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: file)
        }
        UserDefaults.standard.set("old", forKey: "KoruResetCheck")
        let keepsPassword = ProxyPasswords.set("secret", for: profile)
        say("  · the Keychain takes a password here: \(keepsPassword)")
        try await signIn(to: profile)
        let webKit = reset.library.appendingPathComponent("WebKit", isDirectory: true)
        try await waitUntil("a profile's website data is inside the folders a reset empties") { contains(webKit, profile) }

        // No process to wait for: this one stays to look at what the other did.
        try reset.request(.init(processID: nil, updateChannel: .nightly))
        try await AppResetFlow.openAnotherKoru()
        try await waitUntil("the Koru that opens finishes the reset") { !files.fileExists(atPath: reset.markerURL.path) }

        try expect(!files.fileExists(atPath: tabs.path), "profiles and tabs are gone")
        try expect(!files.fileExists(atPath: cached.path), "caches are gone")
        try expect(!contains(webKit, profile), "cookies and website data are gone")
        try expect(ProxyPasswords.password(for: profile) == nil, "proxy passwords are gone from the Keychain")
        try await waitUntil("app preferences are gone") { UserDefaults.standard.string(forKey: "KoruResetCheck") == nil }
        let settings = JSONFileStore<BrowserSettings>(url: reset.storage.appendingPathComponent("Settings.json")).load()
        try expect(settings?.hasCompletedOnboarding == false, "the welcome tour shows again")
        try expect(settings?.updateChannel == .nightly, "the update channel stays")
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: reset.bundleID)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        try expect(!others.isEmpty, "Koru is open again after the reset")
        for other in others { other.forceTerminate() }
    }

    /// Leaves a cookie in the profile's own website data store.
    private static func signIn(to profile: UUID) async throws {
        let store = WKWebsiteDataStore(forIdentifier: profile)
        let cookie = HTTPCookie(properties: [.name: "session", .value: "1", .domain: "example.com", .path: "/",
                                             .expires: Date.now.addingTimeInterval(86_400)])
        guard let cookie else { throw Failure(description: "the test cookie is wrong") }
        await store.httpCookieStore.setCookie(cookie)
        try expect(await store.httpCookieStore.allCookies().count == 1, "a profile is signed in to a site")
    }

    /// Whether WebKit has a folder for this profile. WebKit writes its identifiers in lowercase or uppercase.
    private static func contains(_ folder: URL, _ profile: UUID) -> Bool {
        let paths = FileManager.default.enumerator(atPath: folder.path)
        while let path = paths?.nextObject() as? String {
            if path.localizedCaseInsensitiveContains(profile.uuidString) { return true }
        }
        return false
    }
}
#endif
