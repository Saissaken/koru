import BrowserCore
import Foundation
import Network
import Security
import WebKit

/// A profile's proxy (`ProfileProxy`) on its WebKit data stores, and its password in the Keychain.
extension WebEngine {
    /// Sends the store's new connections through `proxy`, or the Mac's own settings for nil.
    /// Never falls back to a direct connection when the proxy can't be reached. Connections
    /// already open stay as they were until Koru restarts, and HTTP/3 never uses the proxy
    /// (WebKit's limits; see `ProfileProxy`).
    @MainActor
    public static func apply(_ proxy: ProfileProxy?, password: String?, to store: WKWebsiteDataStore) {
        store.proxyConfigurations = proxy.map { proxyConfigurations(for: $0, password: password) } ?? []
    }

    /// The configuration for `proxy`, without a fallback to a direct connection; Koru's own requests
    /// for a profile's sites (their icons) use it too. Empty for a port that can't be one.
    public static func proxyConfigurations(for proxy: ProfileProxy, password: String?) -> [ProxyConfiguration] {
        guard let port = UInt16(exactly: proxy.port).flatMap(NWEndpoint.Port.init(rawValue:)) else { return [] }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(proxy.host), port: port)
        var configuration = switch proxy.kind {
        case .http: ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: nil)
        case .socks5: ProxyConfiguration(socksv5Proxy: endpoint)
        }
        if let username = proxy.username {
            configuration.applyCredential(username: username, password: password ?? "")
        }
        configuration.allowFailover = false
        return [configuration]
    }
}

/// Proxy passwords, one per profile, as generic passwords in the login Keychain.
public enum ProxyPasswords {
    private static let service = "Koru Proxy"

    private static func query(_ profile: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: profile.uuidString]
    }

    public static func password(for profile: UUID) -> String? {
        var request = query(profile)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Keeps the password, or removes it for nil or empty. False when the Keychain refused.
    @discardableResult
    public static func set(_ password: String?, for profile: UUID) -> Bool {
        let removed = SecItemDelete(query(profile) as CFDictionary)
        guard let password, !password.isEmpty else { return removed == errSecSuccess || removed == errSecItemNotFound }
        var item = query(profile)
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        item[kSecAttrLabel as String] = "Koru proxy password"
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    /// Forgets every profile's password (`app.reset`).
    public static func removeAll() {
        let all: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        // The login Keychain may take one item away per call.
        var calls = 0
        while calls < 200, SecItemDelete(all as CFDictionary) == errSecSuccess { calls += 1 }
    }
}
