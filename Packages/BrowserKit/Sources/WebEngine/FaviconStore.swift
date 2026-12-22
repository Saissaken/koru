import AppKit
import BrowserCore
import IconDecoding
import Observation

/// Site icons by host: memory, then a disk cache, then the network.
/// Icons load like a private page: Safari's user agent, no cookies, no shared HTTP cache, so the
/// request looks like any other and carries nothing from your profiles. Hosts from a private
/// window stay in memory and never reach the disk. Icons come only from public addresses, or from
/// the page's own server when the page is local (`FaviconFetchPolicy`), redirects included.
/// Icons are decoded only by the sandboxed `IconDecoder` service (`IconDecoderClient`); the disk
/// keeps the decoded pixels (`IconPixels`), so nothing here parses an image file.
/// The disk cache is read and written off the main thread, and each site's icon is observed on its own, so
/// one arriving redraws only the views showing that site (docs/audits/PERFORMANCE_AUDIT.md, P11).
/// Memory keeps the icons of the `maxSitesInMemory` sites used last; an older one comes back from disk.
@MainActor
public final class FaviconStore {
    public static let shared = FaviconStore()
    /// Sites whose icon stays in memory, about 16 KB each at 64 px.
    nonisolated static let maxSitesInMemory = 500

    /// One observed icon a host, kept once made so views watching it hear when it changes, until
    /// the site is no longer among the `maxSitesInMemory` used last.
    private var slots: [String: FaviconSlot] = [:]
    private var attempted: Set<String> = []
    /// Sites in the order their icon was last asked for, to drop the oldest past `maxSitesInMemory`.
    private var recent = RecentlyUsed<String>(limit: FaviconStore.maxSitesInMemory)
    /// Hosts whose icon must not be written to disk (seen only in a private window).
    private var memoryOnly: Set<String> = []
    private let decoder = IconDecoderClient()
    /// Writes and deletes the disk cache off the main thread, in order, so a clear comes after earlier writes.
    private let disk = DispatchQueue(label: "koru.favicons", qos: .utility)
    private lazy var urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.httpAdditionalHeaders = ["User-Agent": WebEngine.userAgent(for: nil)]
        return URLSession(configuration: configuration)
    }()
    private let directory: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("Favicons", isDirectory: true)
    }()

    /// The icon for a page's site, if known. Reading it starts a lookup the first time.
    /// `keepsOnDisk` false: for a private window; the icon stays in memory only.
    public func image(for pageURL: URL?, keepsOnDisk: Bool = true) -> NSImage? {
        guard let host = Self.host(of: pageURL) else { return nil }
        if !keepsOnDisk, !attempted.contains(host) { memoryOnly.insert(host) }
        let slot = slot(for: host)
        if !attempted.contains(host) {
            attempted.insert(host)
            if keepsOnDisk {
                loadFromDisk(host, pageURL: pageURL)
            } else {
                fetchFallback(host: host, pageURL: pageURL)
            }
        }
        return slot.image
    }

    private func slot(for host: String) -> FaviconSlot {
        // A dropped site is asked for again from the start: from disk, then the network.
        for old in recent.use(host) {
            slots[old] = nil
            attempted.remove(old)
        }
        if let slot = slots[host] { return slot }
        let slot = FaviconSlot()
        slots[host] = slot
        return slot
    }

    /// Reads the cached pixels off the main thread; without them, asks the site.
    private func loadFromDisk(_ host: String, pageURL: URL?) {
        let file = file(for: host)
        Task {
            let pixels = await Task.detached(priority: .userInitiated) { () -> IconPixels? in
                guard let data = try? Data(contentsOf: file) else { return nil }
                return IconPixels(cacheData: data)
            }.value
            // Cleared meanwhile, or the page's own icon came first.
            guard attempted.contains(host), let slot = slots[host], slot.image == nil else { return }
            if let image = pixels.flatMap(Self.makeImage) {
                slot.image = image
            } else {
                fetchFallback(host: host, pageURL: pageURL)
            }
        }
    }

    private func fetchFallback(host: String, pageURL: URL?) {
        guard let url = pageURL, let fallback = Self.fallbackIcon(for: url) else { return }
        fetch(fallback, host: host, pageURL: url)
    }

    /// The page told us its best icon. `keepsOnDisk` false: for a private window.
    public func update(_ iconURL: URL, for pageURL: URL?, keepsOnDisk: Bool = true) {
        guard let host = Self.host(of: pageURL) else { return }
        if !keepsOnDisk, !attempted.contains(host) { memoryOnly.insert(host) }
        if keepsOnDisk { memoryOnly.remove(host) }
        attempted.insert(host)
        fetch(iconURL, host: host, pageURL: pageURL)
    }

    private func fetch(_ iconURL: URL, host: String, pageURL: URL?) {
        guard FaviconFetchPolicy.allows(iconURL, forPage: pageURL) else { return }
        let redirectGuard = FaviconRedirectGuard(pageURL: pageURL)
        Task {
            var request = URLRequest(url: iconURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.httpShouldHandleCookies = false
            guard let (data, response) = try? await urlSession.data(for: request, delegate: redirectGuard),
                  (200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 200), // A refused redirect ends here as a 3xx.
                  data.count <= IconPixels.maxSourceBytes,
                  FaviconFormat.isAllowed(data),
                  let pixels = await decoder.decode(data),
                  let image = Self.makeImage(pixels) else { return }
            slot(for: host).image = image
            guard !memoryOnly.contains(host) else { return }
            let (directory, file, cached) = (directory, file(for: host), pixels.cacheData)
            disk.async {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try? cached.write(to: file, options: .atomic)
            }
        }
    }

    /// Forgets every icon, in memory and on disk. With History › Clear.
    public func clear() {
        for slot in slots.values { slot.image = nil }
        attempted = []
        memoryOnly = []
        recent.removeAll()
        disk.async { [directory] in try? FileManager.default.removeItem(at: directory) }
    }

    /// Forgets these pages' sites' icons, in memory and on disk, except sites still among `kept`
    /// (icons are kept per site): part of the history was cleared.
    public func forget(_ pageURLs: [URL], keeping kept: [URL]) {
        let hosts = Set(pageURLs.compactMap { Self.host(of: $0) }).subtracting(kept.compactMap { Self.host(of: $0) })
        guard !hosts.isEmpty else { return }
        for host in hosts {
            slots[host]?.image = nil
            attempted.remove(host)
            let file = file(for: host)
            disk.async { try? FileManager.default.removeItem(at: file) }
        }
    }

    nonisolated private static func makeImage(_ pixels: IconPixels) -> NSImage? {
        guard let cgImage = pixels.cgImage else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: pixels.width, height: pixels.height))
    }

    #if DEBUG
    /// For the restore benchmark: puts a site's icon in the disk cache now, as if it was fetched on
    /// an earlier visit.
    public func cacheForBenchmark(_ pixels: IconPixels, for pageURL: URL) {
        guard let host = Self.host(of: pageURL) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? pixels.cacheData.write(to: file(for: host), options: .atomic)
    }
    #endif

    private func file(for host: String) -> URL {
        directory.appendingPathComponent(host.replacingOccurrences(of: "/", with: "_"))
    }

    /// `/favicon.ico` on the page's own server, port included.
    static func fallbackIcon(for pageURL: URL) -> URL? {
        guard var components = URLComponents(url: pageURL, resolvingAgainstBaseURL: false), components.host != nil else { return nil }
        components.user = nil
        components.password = nil
        components.path = "/favicon.ico"
        components.query = nil
        components.fragment = nil
        return components.url
    }

    static func host(of url: URL?) -> String? {
        guard let host = url?.host?.lowercased(), !host.isEmpty else { return nil }
        return HostName.withoutWWW(host)
    }
}

/// One site's icon. Views read it through `FaviconStore.image(for:)` and redraw only when it changes.
@MainActor
@Observable
private final class FaviconSlot {
    var image: NSImage?
}

/// Follows a redirect only to an address the icon itself could have used, so a public icon URL
/// can't bounce the request to a router or a server on this Mac.
/// Not covered: a public name whose DNS answer is a private address (DNS rebinding).
private final class FaviconRedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    let pageURL: URL?

    init(pageURL: URL?) {
        self.pageURL = pageURL
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
        guard let url = request.url, FaviconFetchPolicy.allows(url, forPage: pageURL) else { return nil }
        return request
    }
}
