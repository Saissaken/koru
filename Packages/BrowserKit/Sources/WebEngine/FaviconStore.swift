import AppKit
import BrowserCore
import IconDecoding
import Observation

/// Site icons by host: memory, then a disk cache, then the network.
/// Icons load like a private page: Safari's user agent, no cookies, no shared HTTP cache, so the
/// request looks like any other and carries nothing from your profiles. Hosts from a private
/// window stay in memory and never reach the disk.
/// Icons are decoded only by the sandboxed `IconDecoder` service (`IconDecoderClient`); the disk
/// keeps the decoded pixels (`IconPixels`), so nothing here parses an image file.
@MainActor
@Observable
public final class FaviconStore {
    public static let shared = FaviconStore()

    /// Bumped when an icon arrives from the network, so views showing it refresh.
    private var version = 0
    @ObservationIgnored private var images: [String: NSImage] = [:]
    @ObservationIgnored private var attempted: Set<String> = []
    /// Hosts whose icon must not be written to disk (seen only in a private window).
    @ObservationIgnored private var memoryOnly: Set<String> = []
    @ObservationIgnored private let decoder = IconDecoderClient()
    @ObservationIgnored private lazy var urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.httpAdditionalHeaders = ["User-Agent": WebEngine.userAgent(for: nil)]
        return URLSession(configuration: configuration)
    }()
    @ObservationIgnored private let directory: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("Favicons", isDirectory: true)
    }()

    /// The icon for a page's site, if known. Reading it starts a lookup the first time.
    /// `keepsOnDisk` false: for a private window; the icon stays in memory only.
    public func image(for pageURL: URL?, keepsOnDisk: Bool = true) -> NSImage? {
        _ = version
        guard let host = Self.host(of: pageURL) else { return nil }
        if !keepsOnDisk, !attempted.contains(host) { memoryOnly.insert(host) }
        if let image = images[host] { return image }
        if !attempted.contains(host) {
            attempted.insert(host)
            if keepsOnDisk, let data = try? Data(contentsOf: file(for: host)),
               let image = IconPixels(cacheData: data).flatMap(Self.makeImage) {
                images[host] = image
                return image
            }
            if let url = pageURL, let scheme = url.scheme, let fallback = URL(string: "\(scheme)://\(url.host ?? "")/favicon.ico") {
                fetch(fallback, host: host)
            }
        }
        return nil
    }

    /// The page told us its best icon. `keepsOnDisk` false: for a private window.
    public func update(_ iconURL: URL, for pageURL: URL?, keepsOnDisk: Bool = true) {
        guard let host = Self.host(of: pageURL) else { return }
        if !keepsOnDisk, !attempted.contains(host) { memoryOnly.insert(host) }
        if keepsOnDisk { memoryOnly.remove(host) }
        attempted.insert(host)
        fetch(iconURL, host: host)
    }

    private func fetch(_ iconURL: URL, host: String) {
        guard iconURL.scheme == "https" || iconURL.scheme == "http" else { return }
        Task {
            var request = URLRequest(url: iconURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.httpShouldHandleCookies = false
            guard let (data, response) = try? await urlSession.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode ?? 200 < 400,
                  data.count <= IconPixels.maxSourceBytes,
                  FaviconFormat.isAllowed(data),
                  let pixels = await decoder.decode(data),
                  let image = Self.makeImage(pixels) else { return }
            images[host] = image
            version += 1
            guard !memoryOnly.contains(host) else { return }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? pixels.cacheData.write(to: file(for: host), options: .atomic)
        }
    }

    /// Forgets every icon, in memory and on disk. With History › Clear.
    public func clear() {
        images = [:]
        attempted = []
        memoryOnly = []
        version += 1
        try? FileManager.default.removeItem(at: directory)
    }

    nonisolated private static func makeImage(_ pixels: IconPixels) -> NSImage? {
        guard let cgImage = pixels.cgImage else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: pixels.width, height: pixels.height))
    }

    private func file(for host: String) -> URL {
        directory.appendingPathComponent(host.replacingOccurrences(of: "/", with: "_"))
    }

    static func host(of url: URL?) -> String? {
        guard let host = url?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
