#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebKit

/// WebRTC IP protection in real WebKit: connections are relay-only in the page and in frames the
/// page makes, one that can't connect shows a badge, and "Allow WebRTC on This Site" lifts it.
extension SmokeTest {
    static func checkWebRTCProtection(model: BrowserModel) async throws {
        struct Status: Decodable {
            var isEnabled: Bool
            var allowedSites: [String]
        }
        func status() async throws -> Status {
            try JSONDecoder().decode(Status.self, from: Data(try await model.run(CommandInvocation(.webRTCStatus)).text.utf8))
        }
        let initial = try await status()
        try expect(initial.isEnabled, "WebRTC IP protection is on by default")

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the WebRTC page") }
        let page = model.page(for: tab)
        func load() async throws {
            let ready = ContinuousClock.now + .seconds(5)
            while page.webView.isLoading, ContinuousClock.now < ready { try await Task.sleep(for: .milliseconds(100)) }
            page.webView.loadHTMLString(webRTCPage, baseURL: URL(string: "https://webrtc-test.example/"))
            try await waitUntil("the WebRTC page loads") { page.webView.title == "WebRTC test" && !page.webView.isLoading }
        }
        let policies = """
        const stun = { iceServers: [{ urls: 'stun:stun.example.com:3478' }] };
        const frame = document.createElement('iframe');
        document.body.appendChild(frame);
        const own = new RTCPeerConnection(stun);
        const inHTML = new frames[0].RTCPeerConnection(stun);
        const framed = new frames[1].RTCPeerConnection(stun);
        const base = Object.getPrototypeOf(RTCPeerConnection) === Function.prototype ? 'wrapped' : 'native';
        return [own, inHTML, framed].map((c) => c.getConfiguration().iceTransportPolicy).concat(base, typeof koruWebRTCProtection, typeof koruWebRTCHandler).join(',');
        """
        try await load()
        let protected = await page.pageValue(policies)
        try expect(protected == "relay,relay,relay,wrapped,undefined,undefined", "connections are relay-only, in frames too, and the page can't read the allowed sites or the handler's name (\(protected ?? "nil"))")

        let candidates = await page.pageValue("""
        const connection = new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.example.com:3478' }] });
        let count = 0;
        connection.onicecandidate = (event) => { if (event.candidate) count += 1; };
        connection.createDataChannel('koru');
        await connection.setLocalDescription(await connection.createOffer());
        for (let i = 0; i < 50 && connection.iceGatheringState !== 'complete'; i++) await new Promise((r) => setTimeout(r, 100));
        return count;
        """)
        // WebKit may never finish gathering when relay-only with no TURN server; what matters is that nothing was found.
        try expect(candidates == "0", "without a TURN server no address is gathered (\(candidates ?? "nil"))")
        try await waitUntil("the page shows that a connection was stopped") { model.pageBadge(featureID: "webrtc-protection")?.count == 1 }

        try await model.run(CommandInvocation(.webRTCAllowForSite, ["site": .string("webrtc-test.example"), "enabled": .boolean(true)]))
        let allowedSites = try await status().allowedSites
        try expect(allowedSites == ["webrtc-test.example"], "webRTC.allowForSite allows a site")
        try await load()
        let allowed = await page.pageValue(policies)
        try expect(allowed == "all,all,all,native,undefined,undefined", "an allowed site makes direct connections (\(allowed ?? "nil"))")
        try expect(model.pageBadge(featureID: "webrtc-protection") == nil, "a new page starts without the badge")
        try await model.run(CommandInvocation(.webRTCAllowForSite, ["site": .string("webrtc-test.example")]))
        let afterwards = try await status().allowedSites
        try expect(afterwards.isEmpty, "running it again protects the site again")
        let found = model.suggestions(for: "allow webrtc").map(\.id)
        try expect(found.contains { $0.hasPrefix("command:webRTC.allowForSite") }, "⌘T finds Allow WebRTC on This Site (\(found.prefix(6)))")
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
    }

    private static let webRTCPage = """
    <!doctype html><html><head><title>WebRTC test</title></head><body><p>WebRTC test</p><iframe></iframe></body></html>
    """
}
#endif
