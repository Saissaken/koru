import Foundation
import Testing
@testable import BrowserCore

@Suite struct DeveloperModeTests {
    @Test(arguments: [
        "http://localhost:3000/", "http://LOCALHOST", "https://localhost:8443/admin", "http://127.0.0.1:5173",
        "http://127.1.2.3", "http://[::1]:8080/", "http://0.0.0.0:4000", "http://app.localhost:3000", "https://shop.test",
    ])
    func local(address: String) {
        #expect(DeveloperMode.isLocalSite(URL(string: address)))
    }

    @Test(arguments: [
        "https://example.com", "http://192.168.1.1/", "http://printer.local", "file:///Users/me/index.html",
        "about:blank", "http://localhost.example.com", "http://127.0.0.1.example.com", "http://test.com",
    ])
    func notLocal(address: String) {
        #expect(!DeveloperMode.isLocalSite(URL(string: address)))
    }

    @Test func notLocalWithoutAnAddress() {
        #expect(!DeveloperMode.isLocalSite(nil))
    }

    @Test(arguments: [
        ("http://localhost:3000/cart?id=2#top", "http://192.168.1.20:3000/cart?id=2#top"),
        ("http://127.0.0.1:5173/", "http://192.168.1.20:5173/"),
        ("http://app.localhost:3000/", "http://192.168.1.20:3000/"),
    ])
    func phoneAddress(page: String, phone: String) {
        #expect(DeveloperMode.phoneURL(for: URL(string: page), macAddress: "192.168.1.20")?.absoluteString == phone)
    }

    @Test func phoneAddressHasNoPassword() {
        #expect(DeveloperMode.phoneURL(for: URL(string: "http://admin:secret@localhost:8080/"), macAddress: "10.0.0.2")?.absoluteString
            == "http://10.0.0.2:8080/")
    }

    @Test(arguments: [
        ("http://localhost:5173/dashboard?tab=security#top", "localhost:5173/dashboard?tab=security"),
        ("http://admin:secret@localhost:8080/", "localhost:8080/"),
        ("https://shop.test/", "shop.test/"),
        ("http://[::1]:3000/a", "[::1]:3000/a"),
    ])
    func shownAddress(page: String, shown: String) {
        #expect(DeveloperMode.address(URL(string: page)!) == shown)
    }

    @Test func noPhoneAddress() {
        // A .test name only means something on this Mac.
        #expect(DeveloperMode.phoneURL(for: URL(string: "https://shop.test/"), macAddress: "192.168.1.20") == nil)
        #expect(DeveloperMode.phoneURL(for: URL(string: "https://example.com/"), macAddress: "192.168.1.20") == nil)
        // Not an address the phone can reach.
        #expect(DeveloperMode.phoneURL(for: URL(string: "http://localhost:3000/"), macAddress: "8.8.8.8") == nil)
    }

    @Test(arguments: [("10.0.0.5", true), ("172.16.0.1", true), ("172.31.255.1", true), ("172.32.0.1", false),
                      ("192.168.0.10", true), ("192.169.0.1", false), ("127.0.0.1", false), ("10.0.0", false), ("10.0.0.256", false)])
    func privateAddresses(address: String, isPrivate: Bool) {
        #expect(DeveloperMode.isPrivateIPv4(address) == isPrivate)
    }

    @Test func onByDefaultAndSaved() throws {
        #expect(BrowserSettings().developerMode)
        var settings = BrowserSettings()
        settings.developerMode = false
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(!decoded.developerMode)
    }
}
