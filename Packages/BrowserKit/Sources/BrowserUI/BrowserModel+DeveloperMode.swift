import BrowserCore
import Darwin
import Foundation

/// Developer mode (`dev.mode`): pages served from this Mac get their full address, a colored
/// border, their console errors, device sizes and a QR code for a phone. See `DeveloperMode`.
extension BrowserModel {
    func setDeveloperMode(_ invocation: CommandInvocation) -> CommandResult {
        settings.developerMode = invocation.boolean("on") ?? !settings.developerMode
        return CommandResult(settings.developerMode
            ? String(localized: "Developer mode is on for pages on this Mac.")
            : String(localized: "Developer mode is off."))
    }

    /// Whether a tab's page gets developer mode: it's on, and the page is served from this Mac.
    func isDeveloperPage(_ id: Tab.ID?) -> Bool {
        settings.developerMode && DeveloperMode.isLocalSite(id.flatMap { tabs.tab($0)?.url })
    }

    /// Console errors of the page in front, since it last started loading.
    var selectedConsoleErrors: Int {
        tabs.selectedID.flatMap { session.consoleErrorCounts[$0] } ?? 0
    }

    /// The page in front as a phone on the same Wi-Fi opens it, or nil.
    var selectedPhoneURL: URL? {
        guard let address = Self.macNetworkAddress() else { return nil }
        return DeveloperMode.phoneURL(for: tabs.selected?.url, macAddress: address)
    }

    /// This Mac's private IPv4 address on Wi-Fi or Ethernet, the one a phone nearby can reach.
    static func macNetworkAddress() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return nil }
        defer { freeifaddrs(first) }
        var found: [(name: String, address: String)] = []
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let socket = entry.ifa_addr, socket.pointee.sa_family == UInt8(AF_INET),
                  entry.ifa_flags & UInt32(IFF_UP) != 0, entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socket, socklen_t(socket.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let address = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if DeveloperMode.isPrivateIPv4(address) { found.append((String(cString: entry.ifa_name), address)) }
        }
        // Wi-Fi or the built-in port first (en0), then any other.
        return (found.first { $0.name == "en0" } ?? found.first)?.address
    }
}
