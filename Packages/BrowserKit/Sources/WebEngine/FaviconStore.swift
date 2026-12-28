import AppKit
import BrowserCore
import IconDecoding
import Network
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
    private lazy var urlSession = URLSession(configuration: Self.sessionConfiguration())
    /// The proxy a site's icon must go through: that of a profile with a proxy that shows the site.
    /// Set by the app; nil goes straight to the site. Without it, a page seen through a proxy could
    /// learn your own address from Koru's request for its icon (NAV4-1).
    public var proxy: @MainActor (_ host: String) -> (setting: ProfileProxy, password: String?)? = { _ in nil }
    /// A session for each proxy icons went through.
    private var proxiedSessions: [ProxiedSessionKey: URLSession] = [:]

    private struct ProxiedSessionKey: Hashable {
        var setting: ProfileProxy
        var password: String?
    }

    private static func sessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.httpAdditionalHeaders = ["User-Agent": WebEngine.userAgent(for: nil)]
        return configuration
    }

    /// The session for a page's icons: through its profile's proxy when it has one. Nil when that
    /// proxy can't be used: the icon isn't fetched rather than fetched straight.
    private func session(forPage pageURL: URL?) -> URLSession? {
        guard let host = Self.host(of: pageURL), let route = proxy(host) else { return urlSession }
        let key = ProxiedSessionKey(setting: route.setting, password: route.password)
        if let existing = proxiedSessions[key] { return existing }
        let proxies = WebEngine.proxyConfigurations(for: route.setting, password: route.password)
        guard !proxies.isEmpty else { return nil }
        // A proxy changed: the old sessions go.
        if proxiedSessions.count >= 8 {
            for old in proxiedSessions.values { old.finishTasksAndInvalidate() }
            proxiedSessions = [:]
        }
        let configuration = Self.sessionConfiguration()
        configuration.proxyConfigurations = proxies
        let session = URLSession(configuration: configuration)
        proxiedSessions[key] = session
        return session
    }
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

    /// Whether the icon `image(for:)` gave is only a dark or only a light shape, which needs a plate
    /// behind it on a background of the same tone.
    public func tone(for pageURL: URL?) -> IconTone? {
        Self.host(of: pageURL).flatMap { slots[$0]?.tone }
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
            if let pixels, let image = Self.makeImage(pixels) {
                slot.show(image, tone: pixels.tone)
            } else {
                fetchFallback(host: host, pageURL: pageURL)
            }
        }
    }

    /// Asks the site for its icon without opening the page: `/favicon.ico` first, then the icons its
    /// front page declares. A tab that hasn't loaded, like an imported one, has nobody else to ask.
    private func fetchFallback(host: String, pageURL: URL?) {
        guard let pageURL, let icon = Self.serverURL(of: pageURL, path: "/favicon.ico"),
              let front = Self.serverURL(of: pageURL, path: "/") else { return }
        Task {
            if let pixels = await load(icon, pageURL: pageURL) { return keep(pixels, host: host, unlessKnown: true) }
            guard slots[host]?.image == nil else { return }
            for candidate in await declaredIcons(of: front) {
                if let pixels = await load(candidate, pageURL: pageURL) { return keep(pixels, host: host, unlessKnown: true) }
            }
        }
    }

    /// The icons a site's front page declares, best first.
    private func declaredIcons(of page: URL) async -> [URL] {
        guard let (data, response) = await get(page, pageURL: page) else { return [] }
        let html = String(decoding: data.prefix(SiteIconLinks.maxPageBytes), as: UTF8.self)
        return SiteIconLinks.candidates(in: html, page: response.url ?? page)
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
        Task {
            if let pixels = await load(iconURL, pageURL: pageURL) { keep(pixels, host: host) }
        }
    }

    /// Downloads an icon and decodes it in the sandboxed service.
    private func load(_ iconURL: URL, pageURL: URL?) async -> IconPixels? {
        guard let (data, _) = await get(iconURL, pageURL: pageURL),
              data.count <= IconPixels.maxSourceBytes, FaviconFormat.isAllowed(data) else { return nil }
        return await decoder.decode(data)
    }

    /// One request like a private page's: no cookies, no cache, only addresses the page may use.
    private func get(_ url: URL, pageURL: URL?) async -> (data: Data, response: URLResponse)? {
        guard FaviconFetchPolicy.allows(url, forPage: pageURL), let session = session(forPage: pageURL) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpShouldHandleCookies = false
        guard let (data, response) = try? await session.data(for: request, delegate: FaviconRedirectGuard(pageURL: pageURL)),
              (200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 200) else { return nil } // A refused redirect ends here as a 3xx.
        return (data, response)
    }

    /// Shows an icon and caches it. `unlessKnown`: the page's own icon, if it came first, stays.
    private func keep(_ pixels: IconPixels, host: String, unlessKnown: Bool = false) {
        guard let image = Self.makeImage(pixels) else { return }
        let slot = slot(for: host)
        if unlessKnown, slot.image != nil { return }
        slot.show(image, tone: pixels.tone)
        guard !memoryOnly.contains(host) else { return }
        let (directory, file, cached) = (directory, file(for: host), pixels.cacheData)
        disk.async {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? cached.write(to: file, options: .atomic)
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

    /// A path like `/favicon.ico` on the page's own server, port included.
    static func serverURL(of pageURL: URL, path: String) -> URL? {
        guard var components = URLComponents(url: pageURL, resolvingAgainstBaseURL: false), components.host != nil else { return nil }
        components.user = nil
        components.password = nil
        components.path = path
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
    private(set) var tone: IconTone?

    func show(_ image: NSImage, tone: IconTone?) {
        self.tone = tone
        self.image = image
    }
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
