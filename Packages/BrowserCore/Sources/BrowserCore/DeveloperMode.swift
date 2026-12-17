import Foundation

/// Developer mode (`dev.mode`): a site served from this Mac, like `localhost:3000`, shows its full
/// address, a colored border, its console errors, device sizes and a QR code that opens it on a
/// phone on the same Wi-Fi. Pure, so it's tested on Linux.
public enum DeveloperMode {
    /// A page served from this Mac: localhost, a loopback address, or a `.localhost` or `.test` name.
    /// Not other addresses on the network, like a router's page.
    public static func isLocalSite(_ url: URL?) -> Bool {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host?.lowercased(), !host.isEmpty else { return false }
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        if host == "localhost" || host == "::1" || host == "0.0.0.0" { return true }
        if host.hasSuffix(".localhost") || host.hasSuffix(".test") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.first == "127" && parts.allSatisfy { UInt8($0) != nil }
    }

    /// The address a phone on the same network opens: the page with this Mac's network address in
    /// place of localhost. Nil when the page isn't local or the address isn't a private IPv4 one.
    public static func phoneURL(for url: URL?, macAddress: String) -> URL? {
        guard isLocalSite(url), let url, isPrivateIPv4(macAddress),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        // Only loopback names mean this Mac; a .test name means whatever the Mac maps it to.
        let host = components.host?.lowercased() ?? ""
        guard host == "localhost" || host == "[::1]" || host == "::1" || host == "0.0.0.0" || host.hasPrefix("127.") || host.hasSuffix(".localhost")
        else { return nil }
        components.host = macAddress
        components.user = nil
        components.password = nil
        return components.url
    }

    /// A local page's address as the address pill shows it: host, port, path and query, without
    /// the scheme or a user name and password, so the port shows and credentials never do.
    public static func address(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false), components.host != nil else { return url.absoluteString }
        components.user = nil
        components.password = nil
        components.fragment = nil
        let text = components.string ?? url.absoluteString
        guard let scheme = components.scheme, text.hasPrefix(scheme + "://") else { return text }
        return String(text.dropFirst(scheme.count + 3))
    }

    /// 10.x, 172.16–31.x and 192.168.x: addresses a phone on the same Wi-Fi can reach.
    public static func isPrivateIPv4(_ address: String) -> Bool {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        guard parts.count == 4, address.split(separator: ".", omittingEmptySubsequences: false).count == 4 else { return false }
        switch (parts[0], parts[1]) {
        case (10, _), (192, 168): return true
        case (172, 16...31): return true
        default: return false
        }
    }

    /// The device sizes developer mode offers, the ones of responsive design mode.
    public static var devices: [ResponsiveViewport.Device] { ResponsiveViewport.Device.allCases }
}
