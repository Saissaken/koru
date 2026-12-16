import AppKit
import Observation

/// Site icons by host: memory, then a disk cache, then the network. Private tabs pass
/// `keepsOnDisk: false`: their icons stay in memory and are fetched with an ephemeral session.
@MainActor
@Observable
public final class FaviconStore {
    public static let shared = FaviconStore()

    /// Bumped when an icon arrives from the network, so views showing it refresh.
    private var version = 0
    @ObservationIgnored private var images: [String: NSImage] = [:]
    @ObservationIgnored private var attempted: Set<String> = []
    @ObservationIgnored private let directory: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("Favicons", isDirectory: true)
    }()

    /// The icon for a page's site, if known. Reading it starts a lookup the first time.
    public func image(for pageURL: URL?, keepsOnDisk: Bool = true) -> NSImage? {
        _ = version
        guard let host = Self.host(of: pageURL) else { return nil }
        if let image = images[host] { return image }
        if !attempted.contains(host) {
            attempted.insert(host)
            if let image = NSImage(contentsOf: file(for: host)) {
                images[host] = image
                return image
            }
            if let url = pageURL, let scheme = url.scheme, let fallback = URL(string: "\(scheme)://\(url.host ?? "")/favicon.ico") {
                fetch(fallback, host: host, keepsOnDisk: keepsOnDisk)
            }
        }
        return nil
    }

    /// The page told us its best icon.
    public func update(_ iconURL: URL, for pageURL: URL?, keepsOnDisk: Bool = true) {
        guard let host = Self.host(of: pageURL) else { return }
        attempted.insert(host)
        fetch(iconURL, host: host, keepsOnDisk: keepsOnDisk)
    }

    /// No cookies, no disk cache: for icons of private tabs.
    @ObservationIgnored private let ephemeralSession = URLSession(configuration: .ephemeral)

    private func fetch(_ iconURL: URL, host: String, keepsOnDisk: Bool) {
        guard iconURL.scheme == "https" || iconURL.scheme == "http" else { return }
        Task {
            var request = URLRequest(url: iconURL, cachePolicy: keepsOnDisk ? .returnCacheDataElseLoad : .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.httpShouldHandleCookies = false
            let session = keepsOnDisk ? URLSession.shared : ephemeralSession
            guard let (data, response) = try? await session.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode ?? 200 < 400,
                  data.count < 1_000_000,
                  let image = NSImage(data: data), image.isValid else { return }
            images[host] = image
            version += 1
            guard keepsOnDisk else { return }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: file(for: host), options: .atomic)
        }
    }

    private func file(for host: String) -> URL {
        directory.appendingPathComponent(host.replacingOccurrences(of: "/", with: "_"))
    }

    static func host(of url: URL?) -> String? {
        guard let host = url?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
