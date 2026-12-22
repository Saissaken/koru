import Foundation

// WebRTC IP protection: the WebRTCProtection feature declares these (`BrowserFeature.commands`), so they're in the
// catalog, ⌘T and MCP only while the feature is in the app (AR-10).
extension CommandID {
    public static let webRTCAllowForSite: CommandID = "webRTC.allowForSite"
    public static let webRTCStatus: CommandID = "webRTC.status"
}

public enum WebRTCCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.webRTCAllowForSite, title: "Allow WebRTC on This Site",
              summary: "Lets a site make direct WebRTC connections, which can show your IP address even with a VPN, or protects it again. Default: the current site, the opposite of now.",
              keywords: ["webrtc", "ip", "leak", "vpn", "call", "video call", "peer", "stun", "turn", "broken"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site."),
                          .init("enabled", .boolean, required: false, summary: "Allow direct connections there. Default: the opposite of now.")],
              symbol: "network.badge.shield.half.filled", availableToAgents: false),
        .init(.webRTCStatus, title: "WebRTC Protection Status",
              summary: "Whether WebRTC IP protection is on, on the current site and overall, with the allowed sites.",
              keywords: ["webrtc", "ip", "vpn"], symbol: "network.badge.shield.half.filled", showsInCommandBar: false),
    ]
}
