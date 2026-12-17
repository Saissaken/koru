import Foundation

// WebRTC IP protection without WebKit: the settings the page script reads. The WebRTCProtection
// feature makes every RTCPeerConnection relay-only, so a call goes through the site's TURN servers
// and no STUN request or local address can show your IP, even past a VPN. Sites you allow keep
// direct connections; they use the same list type as the ad blocker, with their subdomains.

public enum WebRTCProtectionScript {
    /// `var koruWebRTCProtection = {"allowedSites":[...]};`. The script leaves those sites, their
    /// subdomains and every frame inside them alone.
    public static func settings(allowing sites: AdBlockSites) -> String {
        sites.scriptVariable("koruWebRTCProtection", key: "allowedSites")
    }
}

extension AdBlockSites {
    /// `var <name> = {"<key>":["a.org","b.com"]};`, for a feature script that runs before its engine.
    func scriptVariable(_ name: String, key: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let json = (try? encoder.encode([key: allowed])).map { String(decoding: $0, as: UTF8.self) } ?? #"{"\#(key)":[]}"#
        return "var \(name) = \(json);\n"
    }
}
