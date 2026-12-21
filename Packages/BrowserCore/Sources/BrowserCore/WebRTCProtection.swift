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

    /// `const koruWebRTCHandler = "…";`: the name of the page-world handler the script reports to.
    /// Random for each launch (`PageScriptName`): a fixed name let any site tell that you use Koru
    /// (ZZ-2, again in WEB3-1). Set inside the script's own function, so the page can't read it.
    public static func handler(named name: String) -> String {
        "const koruWebRTCHandler = \(PageScriptName.literal(name));\n"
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
