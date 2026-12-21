#if DEBUG
import Foundation

// The weekly top-site sweep (`.github/workflows/site-sweep.yml`, docs/audits/COMPAT_AUDIT.md):
// the CI Mac loads popular public pages without signing in, one by one in a real tab
// (`-SiteSweep <report.json>`), so we learn when a site starts refusing or breaking WebKit.
// It only reports: no site can fail CI. Debug builds only, like the smoke test; the release app
// never contacts these sites by itself.

/// The sites, the result of each visit, and the report the workflow publishes.
public enum SiteSweep {
    public struct Site: Codable, Equatable, Sendable {
        public var name: String
        public var url: URL
        /// A video call site: the sweep also opens the camera there and keeps what the page says.
        public var isCall: Bool

        public init(_ name: String, _ address: String, isCall: Bool = false) {
            self.name = name
            self.isCall = isCall
            // The list below is fixed and tested, so a bad address is a programming error.
            guard let url = URL(string: address) else { preconditionFailure("bad sweep address \(address)") }
            self.url = url
        }
    }

    /// Home pages that work without an account. A sign-in wall is fine: it's what people see first.
    public static let sites: [Site] = [
        Site("Google", "https://www.google.com/"),
        Site("YouTube", "https://www.youtube.com/"),
        Site("Wikipedia", "https://en.wikipedia.org/wiki/Main_Page"),
        Site("Amazon", "https://www.amazon.com/"),
        Site("Reddit", "https://www.reddit.com/"),
        Site("GitHub", "https://github.com/"),
        Site("Netflix", "https://www.netflix.com/"),
        Site("Microsoft", "https://www.microsoft.com/"),
        Site("Apple", "https://www.apple.com/"),
        Site("LinkedIn", "https://www.linkedin.com/"),
        Site("X", "https://x.com/"),
        Site("Instagram", "https://www.instagram.com/"),
        Site("Facebook", "https://www.facebook.com/"),
        Site("Mercado Libre", "https://www.mercadolibre.com/"),
        Site("eBay", "https://www.ebay.com/"),
        Site("Stack Overflow", "https://stackoverflow.com/questions"),
        Site("Figma", "https://www.figma.com/"),
        Site("Notion", "https://www.notion.com/"),
        Site("Canva", "https://www.canva.com/"),
        Site("Slack", "https://slack.com/"),
        Site("Discord", "https://discord.com/"),
        Site("Zoom", "https://www.zoom.com/"),
        Site("Spotify", "https://open.spotify.com/"),
        Site("Twitch", "https://www.twitch.tv/"),
        Site("ChatGPT", "https://chatgpt.com/"),
        Site("Claude", "https://claude.ai/"),
        Site("Bing", "https://www.bing.com/"),
        Site("BBC", "https://www.bbc.com/"),
        Site("The New York Times", "https://www.nytimes.com/"),
        Site("Yahoo", "https://www.yahoo.com/"),
        // Video calls: does the site let WebKit in, and does the camera open on its page?
        Site("Google Meet", "https://meet.google.com/", isCall: true),
        Site("Zoom web client", "https://app.zoom.us/wc/join", isCall: true),
        Site("Teams", "https://teams.live.com/v2/", isCall: true),
        Site("Webcasts WebRTC check", "https://webcasts.com/webrtc/", isCall: true),
    ]

    /// Seconds a site gets before the sweep moves on.
    public static let timeout: Double = 20
    /// A page that took longer than this to finish loading is reported as slow.
    public static let slowAfter: Double = 8

    /// How a visit went, worst first.
    public enum Outcome: String, Codable, Sendable, CaseIterable {
        /// The page's web content process ended at least once.
        case crash
        /// The page didn't load: Koru's error page, a certificate problem, or an HTTP error status.
        case error
        /// It loaded, but took longer than `slowAfter` or was still loading at `timeout`.
        case slow
        case ok
    }

    public struct Result: Codable, Equatable, Sendable {
        public var name: String
        public var url: URL
        /// Where the tab ended up after redirects; nil when it never got an address.
        public var finalURL: URL?
        /// The page's own HTTP status, when WebKit gave it.
        public var status: Int?
        /// From asking for the page to the end of its load, or to the timeout.
        public var seconds: Double
        public var timedOut: Bool
        /// Times the web content process ended during the visit.
        public var crashes: Int
        /// Why the main frame didn't load, in words for the report.
        public var errors: [String]
        public var outcome: Outcome
        /// Call sites only: what getUserMedia gave the page, e.g. "playing 640x360 stopped 0x0".
        public var camera: String?
        /// Call sites only: the start of the page's visible text, to spot "browser not supported".
        public var pageText: String?

        public init(site: Site, finalURL: URL?, status: Int?, seconds: Double, timedOut: Bool, crashes: Int, errors: [String]) {
            name = site.name
            url = site.url
            self.finalURL = finalURL
            self.status = status
            self.seconds = seconds
            self.timedOut = timedOut
            self.crashes = crashes
            self.errors = errors
            outcome = SiteSweep.classify(status: status, seconds: seconds, timedOut: timedOut, crashes: crashes, errors: errors)
        }
    }

    public struct Report: Codable, Equatable, Sendable {
        public var date: Date
        /// The app, WebKit and macOS the sweep ran on.
        public var environment: String
        public var results: [Result]

        public init(date: Date, environment: String, results: [Result]) {
            self.date = date
            self.environment = environment
            self.results = results
        }

        public func count(_ outcome: Outcome) -> Int { results.filter { $0.outcome == outcome }.count }
    }

    public static func classify(status: Int?, seconds: Double, timedOut: Bool, crashes: Int, errors: [String]) -> Outcome {
        if crashes > 0 { return .crash }
        if !errors.isEmpty || (status ?? 0) >= 400 { return .error }
        if timedOut || seconds > slowAfter { return .slow }
        return .ok
    }

    /// The report as JSON, for the workflow's artifact. Dates are ISO 8601, keys sorted.
    public static func json(_ report: Report) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(report)
    }

    public static func decode(_ data: Data) throws -> Report {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Report.self, from: data)
    }

    /// The report as a Markdown table, for the job summary.
    public static func markdown(_ report: Report) -> String {
        let day = ISO8601DateFormatter.string(from: report.date, timeZone: TimeZone(identifier: "UTC") ?? .current, formatOptions: [.withFullDate])
        let counts = Outcome.allCases.map { "\(report.count($0)) \($0.rawValue)" }.joined(separator: ", ")
        var lines = [
            "### Top-site sweep, \(day)",
            "",
            "\(report.results.count) sites: \(counts). \(cell(report.environment)).",
            "Report only: a site never fails the run.",
            "",
            "| Site | Result | Status | Load time | Final address | Problems |",
            "|---|---|---|---|---|---|",
        ]
        for result in report.results {
            let time = String(format: "%.1f s", result.seconds) + (result.timedOut ? " (timed out)" : "")
            var problems = result.errors
            if result.crashes > 0 { problems.insert("web process ended \(result.crashes)×", at: 0) }
            let columns = [
                cell(result.name),
                symbol(result.outcome) + " " + result.outcome.rawValue,
                result.status.map(String.init) ?? "–",
                time,
                cell(result.finalURL.map { shortened($0, from: result.url) } ?? "–"),
                cell(problems.isEmpty ? "–" : problems.joined(separator: "; ")),
            ]
            lines.append("| " + columns.joined(separator: " | ") + " |")
        }
        let calls = report.results.filter { $0.camera != nil || $0.pageText != nil }
        if !calls.isEmpty {
            lines += ["", "#### Video calls", ""]
            for result in calls {
                lines.append("- **\(cell(result.name))**: camera \(cell(result.camera ?? "not tried")). Page: \(cell(result.pageText ?? "–"))")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func symbol(_ outcome: Outcome) -> String {
        switch outcome {
        case .ok: "✓"
        case .slow: "◔"
        case .error: "✗"
        case .crash: "‼"
        }
    }

    /// "same" when the page stayed where it was asked for, so the table shows only real redirects.
    static func shortened(_ final: URL, from requested: URL) -> String {
        final == requested ? "same" : final.absoluteString
    }

    /// Text that can't break the table: no pipes, no new lines, not too long.
    static func cell(_ text: String) -> String {
        let flat = text.replacingOccurrences(of: "|", with: "\\|").split(whereSeparator: \.isNewline).joined(separator: " ")
        return flat.count > 160 ? String(flat.prefix(159)) + "…" : flat
    }
}
#endif
