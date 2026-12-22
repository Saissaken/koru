import Foundation

/// A screen size for responsive design mode (`dev.responsive`): the page is laid out at that size,
/// centered in its card, so its CSS media queries and layout match the device.
public struct ResponsiveViewport: Equatable, Sendable, Codable {
    /// A device people test on. The sizes are CSS points, portrait unless the name says otherwise.
    public enum Device: String, CaseIterable, Sendable, Codable {
        case iPhone = "iphone"
        case iPhoneSE = "iphone-se"
        case iPhoneMax = "iphone-max"
        case iPad = "ipad"
        case iPadLandscape = "ipad-landscape"

        public var displayName: String {
            switch self {
            case .iPhone: "iPhone"
            case .iPhoneSE: "iPhone SE"
            case .iPhoneMax: "iPhone Pro Max"
            case .iPad: "iPad"
            case .iPadLandscape: "iPad, landscape"
            }
        }

        public var size: (width: Int, height: Int) {
            switch self {
            case .iPhone: (393, 852)
            case .iPhoneSE: (375, 667)
            case .iPhoneMax: (440, 956)
            case .iPad: (820, 1180)
            case .iPadLandscape: (1180, 820)
            }
        }

        /// iPhones ask for mobile pages. iPads present as a Mac, as Safari on iPad does by default.
        public var isPhone: Bool { self == .iPhone || self == .iPhoneSE || self == .iPhoneMax }
    }

    public static let minimumSide = 200
    public static let maximumSide = 4_000

    public var width: Int
    public var height: Int
    /// nil for a size someone typed.
    public var device: Device?

    public init(width: Int, height: Int, device: Device? = nil) {
        self.width = width
        self.height = height
        self.device = device
    }

    public init(_ device: Device) {
        self.init(width: device.size.width, height: device.size.height, device: device)
    }

    /// iPhones get the iPhone Safari user agent, so sites send their mobile pages.
    public var asksForMobilePages: Bool { device?.isPhone ?? false }

    /// "iPhone, 393 × 852" or "500 × 900".
    public var label: String {
        let size = "\(width) × \(height)"
        return device.map { "\($0.displayName), \(size)" } ?? size
    }

    public enum Choice: Equatable, Sendable {
        case set(ResponsiveViewport)
        case off
    }

    public enum ParseError: Error, Equatable, CustomStringConvertible {
        case unknownDevice(String)
        case badSize
        public var description: String {
            switch self {
            case .unknownDevice(let name):
                "No device called \(name). Use " + Device.allCases.map(\.rawValue).joined(separator: ", ") + " or off."
            case .badSize:
                "Give both width and height, from \(ResponsiveViewport.minimumSide) to \(ResponsiveViewport.maximumSide)."
            }
        }
    }

    /// What `dev.responsive` asked for. With nothing given it toggles: iPhone, or off when a size is on.
    public static func choice(device: String?, width: Int?, height: Int?, current: ResponsiveViewport?) throws -> Choice {
        if width != nil || height != nil {
            guard let width, let height, (minimumSide...maximumSide).contains(width), (minimumSide...maximumSide).contains(height) else {
                throw ParseError.badSize
            }
            return .set(ResponsiveViewport(width: width, height: height))
        }
        guard let name = device?.trimmingCharacters(in: .whitespaces).lowercased(), !name.isEmpty else {
            return current == nil ? .set(ResponsiveViewport(.iPhone)) : .off
        }
        if ["off", "none", "desktop", "mac"].contains(name) { return .off }
        let compact = name.replacingOccurrences(of: " ", with: "-")
        guard let chosen = Device(rawValue: compact) else { throw ParseError.unknownDevice(name) }
        return .set(ResponsiveViewport(chosen))
    }

    /// Where the page goes in a card of `bounds` size: centered, at the top, never bigger than the card.
    public func frame(in bounds: (width: Double, height: Double)) -> (x: Double, y: Double, width: Double, height: Double) {
        let shownWidth = min(Double(width), bounds.width)
        let shownHeight = min(Double(height), bounds.height)
        return (((bounds.width - shownWidth) / 2).rounded(), 0, shownWidth, shownHeight)
    }

    /// Safari on iPhone. iOS freezes the system version in it at 18_6; the Safari version moves.
    public static func iPhoneUserAgent(safariVersion: String) -> String {
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) "
            + "Version/\(safariVersion) Mobile/15E148 Safari/604.1"
    }
}

/// One request a page made, from the page's own resource timing, for `page.network`.
public struct NetworkEntry: Codable, Equatable, Sendable {
    public static let maxURLLength = 2_000

    public var url: String
    /// What asked for it: navigation, script, img, css, fetch, xmlhttprequest, link, iframe, other...
    public var type: String
    /// When it started, in whole milliseconds since 1970 (so it keeps counting across pages),
    /// and how long it took, in milliseconds.
    public var start: Double
    public var duration: Double
    /// Bytes over the network, with headers. 0 when it came from the cache, or when another site
    /// doesn't allow its sizes to be read (no `Timing-Allow-Origin`).
    public var transferSize: Int
    /// The body as it came (compressed) and as the page uses it.
    public var encodedSize: Int
    public var decodedSize: Int
    /// The HTTP status. Always there for the page itself; for other requests only where WebKit
    /// reports it (Safari's engine doesn't fill in `responseStatus` yet).
    public var status: Int?
    /// h2, h3, http/1.1, where known.
    public var networkProtocol: String?

    enum CodingKeys: String, CodingKey {
        case url, type, start, duration, transferSize, encodedSize, decodedSize, status
        case networkProtocol = "protocol"
    }

    public init(url: String, type: String, start: Double, duration: Double, transferSize: Int = 0,
                encodedSize: Int = 0, decodedSize: Int = 0, status: Int? = nil, networkProtocol: String? = nil) {
        self.url = String(url.prefix(Self.maxURLLength))
        self.type = type
        self.start = start
        self.duration = duration
        self.transferSize = transferSize
        self.encodedSize = encodedSize
        self.decodedSize = decodedSize
        self.status = status
        self.networkProtocol = networkProtocol
    }

    /// It came from the cache: a body but nothing over the network.
    public var fromCache: Bool { transferSize == 0 && decodedSize > 0 }
    /// An HTTP error, where the status is known.
    public var failed: Bool { (status ?? 0) >= 400 }
}

/// What agents get from `page.network`.
public struct NetworkReport: Codable, Equatable, Sendable {
    /// Requests that matched, before `limit`.
    public var matched: Int
    /// Bytes over the network for the matched requests.
    public var transferBytes: Int
    public var fromCache: Int
    public var failed: Int
    /// The newest matched requests, in the order they started.
    public var entries: [NetworkEntry]
    public var note: String

    public static let defaultLimit = 50
    public static let maximumLimit = 500
    /// A page keeps its first this many requests; later ones aren't listed.
    public static let pageBuffer = 1_000
    static let note = "From the page's resource timing, its first \(pageBuffer) requests. Sizes are 0 for other sites that don't send "
        + "Timing-Allow-Origin; status is known for the page itself, and for other requests only where WebKit reports it. "
        + "Requests from service workers and downloads are not listed."

    /// Filters the page's requests. `type` matches what asked for it (script, img, fetch...),
    /// `contains` the address, case ignored; `since` keeps requests that started after that time,
    /// so an agent can pass the last `start` it saw and read only what is new. `documentStatus`
    /// fills in the page's own status where WebKit left it out.
    public static func make(from entries: [NetworkEntry], type: String? = nil, contains text: String? = nil,
                            since: Double? = nil, failedOnly: Bool = false, limit: Int = defaultLimit,
                            documentStatus: Int? = nil) -> NetworkReport {
        let entries = entries.map { entry in
            var entry = entry
            if entry.type == "navigation", entry.status == nil { entry.status = documentStatus }
            return entry
        }
        let kind = type?.lowercased()
        let needle = text?.lowercased()
        let matched = entries
            .filter { entry in
                (kind == nil || entry.type.lowercased() == kind)
                    && (needle.map { entry.url.lowercased().contains($0) } ?? true)
                    && (since.map { entry.start > $0 } ?? true)
                    && (!failedOnly || entry.failed)
            }
            .sorted { $0.start < $1.start }
        return NetworkReport(
            matched: matched.count,
            transferBytes: matched.reduce(0) { $0 + $1.transferSize },
            fromCache: matched.filter(\.fromCache).count,
            failed: matched.filter(\.failed).count,
            entries: Array(matched.suffix(min(max(limit, 1), maximumLimit))),
            note: note
        )
    }

    /// Reads what the page script returned: a JSON array of entries. Bad input gives no entries.
    public static func entries(fromJSON text: String?) -> [NetworkEntry] {
        guard let data = text?.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([NetworkEntry].self, from: data)) ?? []
    }

    /// Runs in a Koru script world (the page signals' one) at the start of every page, so the page keeps more than
    /// WebKit's default 250 requests. It runs before the page's own scripts, which may still change it.
    public static let bufferScript = """
    (() => { try { performance.setResourceTimingBufferSize(\(pageBuffer)); } catch (e) {} })();
    """

    /// Runs in the agents' script world: the page shares the timeline but can't see the call.
    public static let pageScript = """
    const origin = performance.timeOrigin;
    const entries = [...performance.getEntriesByType('navigation'), ...performance.getEntriesByType('resource')];
    return JSON.stringify(entries.map(e => ({
      url: String(e.name).slice(0, \(NetworkEntry.maxURLLength)),
      type: e.entryType === 'navigation' ? 'navigation' : (e.initiatorType || 'other'),
      start: Math.round(origin + e.startTime),
      duration: Math.round(e.duration * 10) / 10,
      transferSize: e.transferSize || 0,
      encodedSize: e.encodedBodySize || 0,
      decodedSize: e.decodedBodySize || 0,
      status: typeof e.responseStatus === 'number' ? e.responseStatus : null,
      protocol: e.nextHopProtocol || null
    })));
    """
}
