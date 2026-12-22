import Foundation

// A proxy for each profile (`ProfileProxy`).
extension CommandID {
    public static let profilesSetProxy: CommandID = "profiles.setProxy"
    public static let profilesClearProxy: CommandID = "profiles.clearProxy"
}

extension CommandCatalog {
    static let profileProxyCommands: [CommandDescriptor] = [
        .init(.profilesSetProxy, title: "Set Profile Proxy",
              summary: "Sends a profile's pages, and its containers', through an HTTP or SOCKS5 proxy. The password goes to the Keychain. HTTP/3 doesn't use it.",
              keywords: ["proxy", "socks", "socks5", "http proxy", "network", "vpn", "office"],
              arguments: [.init("host", summary: "The proxy's host name or address."),
                          .init("port", .integer, summary: "The proxy's port, 1 to 65535."),
                          .init("type", required: false, summary: "http or socks5. Default: http."),
                          .init("username", required: false, summary: "The user name, when the proxy asks for one."),
                          .init("password", required: false, summary: "The password, kept in the Keychain."),
                          .init("profile", required: false, summary: "The profile id or name. Default: the active one.")],
              symbol: "network.badge.shield.half.filled", availableToAgents: false),
        .init(.profilesClearProxy, title: "Remove Profile Proxy",
              summary: "A profile's pages go through the Mac's own network settings again, and its proxy password leaves the Keychain.",
              keywords: ["proxy", "socks", "direct", "remove", "network"],
              arguments: [.init("profile", required: false, summary: "The profile id or name. Default: the active one.")],
              symbol: "network", availableToAgents: false),
    ]
}
