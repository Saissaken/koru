import Foundation

/// A crash or hang, kept on this Mac. Holds only what helps fix the bug: versions, the kind of
/// failure and the call stack as binary names and offsets. Never addresses, titles or page content.
public struct CrashReport: Identifiable, Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case crash, hang
    }

    public var id: UUID
    public var date: Date
    public var kind: Kind
    public var appVersion: String
    public var osVersion: String
    /// Like "EXC_BAD_ACCESS (SIGSEGV)" or "Hang 2.4 s". Redacted.
    public var summary: String
    /// The crashed (or main) thread, innermost first: "Koru +1234", "WebKit +5678".
    public var frames: [String]

    public init(id: UUID = UUID(), date: Date, kind: Kind, appVersion: String, osVersion: String, summary: String, frames: [String]) {
        self.id = id
        self.date = date
        self.kind = kind
        self.appVersion = appVersion
        self.osVersion = osVersion
        self.summary = summary
        self.frames = frames
    }

    /// Frames kept per report: enough to see where it happened.
    public static let maxFrames = 40

    /// Reads MetricKit's `MXDiagnosticPayload.jsonRepresentation()`. Unknown fields are ignored,
    /// so a newer macOS can't break it; a payload without diagnostics gives no reports.
    public static func reports(fromMetricKit data: Data, now: Date = Date()) -> [CrashReport] {
        guard let payload = try? JSONDecoder().decode(JSONValue.self, from: data) else { return [] }
        let date = payload["timeStampEnd"]?.stringValue.flatMap(parseDate) ?? now
        var reports: [CrashReport] = []
        for (key, kind) in [("crashDiagnostics", Kind.crash), ("hangDiagnostics", Kind.hang)] {
            guard case .array(let diagnostics)? = payload[key] else { continue }
            for diagnostic in diagnostics {
                let meta = diagnostic["diagnosticMetaData"]
                let summary: String
                switch kind {
                case .crash:
                    let parts = [meta?["exceptionType"], meta?["signal"], meta?["terminationReason"]].compactMap { $0.flatMap(describe) }
                    summary = parts.isEmpty ? "Crash" : parts.joined(separator: " · ")
                case .hang:
                    summary = "Hang " + (meta?["hangDuration"].flatMap(describe) ?? "")
                }
                reports.append(CrashReport(
                    date: date,
                    kind: kind,
                    appVersion: meta?["appVersion"]?.stringValue.map(CrashReportRedactor.redact) ?? "?",
                    osVersion: meta?["osVersion"]?.stringValue.map(CrashReportRedactor.redact) ?? "?",
                    summary: CrashReportRedactor.redact(summary.trimmingCharacters(in: .whitespaces)),
                    frames: frames(diagnostic["callStackTree"])
                ))
            }
        }
        return reports
    }

    /// The attributed thread's frames, innermost first, depth first through `subFrames`.
    static func frames(_ tree: JSONValue?) -> [String] {
        guard case .array(let stacks)? = tree?["callStacks"] else { return [] }
        let attributed = stacks.first { $0["threadAttributed"] == .bool(true) } ?? stacks.first
        guard case .array(let roots)? = attributed?["callStackRootFrames"] else { return [] }
        var result: [String] = []
        var pending = roots
        while !pending.isEmpty, result.count < maxFrames {
            let frame = pending.removeFirst()
            let binary = frame["binaryName"]?.stringValue.map(CrashReportRedactor.binaryName) ?? "?"
            if let offset = frame["offsetIntoBinaryTextSegment"]?.intValue {
                result.append("\(binary) +\(offset)")
            } else {
                result.append(binary)
            }
            if case .array(let children)? = frame["subFrames"] { pending.insert(contentsOf: children, at: 0) }
        }
        return result
    }

    private static func describe(_ value: JSONValue) -> String? {
        switch value {
        case .string(let s):
            return s
        case .number(let n):
            if n.rounded() == n, let whole = value.intValue { return String(whole) }
            return String(n)
        default:
            return nil
        }
    }

    private static func parseDate(_ text: String) -> Date? {
        // MetricKit writes "2026-12-16 05:30:00 +0000". Anything else isn't given to DateFormatter,
        // which crashes on some text (Foundation on Linux, with tag characters).
        guard text.utf8.count <= 40, text.utf8.allSatisfy({ $0 >= 0x20 && $0 < 0x7F }) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter.date(from: text)
    }

    /// The text a person sees, and sends if they choose to share it.
    public var text: String {
        let stamp = ISO8601DateFormatter().string(from: date)
        return """
            Koru \(appVersion) · \(osVersion)
            \(kind == .crash ? "Crash" : "Hang"): \(summary)
            Date: \(stamp)

            \(frames.enumerated().map { "\($0.offset)  \($0.element)" }.joined(separator: "\n"))
            """
    }

    /// A new GitHub issue, filled in, for the person to read and submit. Nothing is sent by itself.
    public func issueURL(repository: String = "Saissaken/koru") -> URL? {
        var components = URLComponents(string: "https://github.com/\(repository)/issues/new")
        let body = "<!-- Read it first: this is everything that will be shared. -->\n```\n\(text)\n```\n\nWhat were you doing when it happened?\n"
        components?.queryItems = [
            URLQueryItem(name: "title", value: "\(kind == .crash ? "Crash" : "Hang") in Koru \(appVersion): \(summary.prefix(60))"),
            URLQueryItem(name: "body", value: String(body.prefix(6000))),
            URLQueryItem(name: "labels", value: "crash"),
        ]
        return components?.url
    }
}

/// Removes anything personal that could slip into a diagnostic: addresses, paths, emails, ids.
public enum CrashReportRedactor {
    // Built once; NSRegularExpression is safe to use from any thread.
    nonisolated(unsafe) private static let patterns: [(NSRegularExpression, String)] = [
        (#"[a-zA-Z][a-zA-Z0-9+.-]*://[^\s"'<>]+"#, "<url>"),
        (#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, "<email>"),
        (#"(/Users|/home|/private/var|/var/folders|/Volumes)/[^\s"'<>]*"#, "<path>"),
        (#"\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b"#, "<id>"),
    ].compactMap { pattern, replacement in
        (try? NSRegularExpression(pattern: pattern)).map { ($0, replacement) }
    }

    public static func redact(_ text: String) -> String {
        var result = text
        for (expression, replacement) in patterns {
            result = expression.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result), withTemplate: replacement
            )
        }
        return result
    }

    /// Binary names are file names, like "Koru" or "WebKit"; anything that looks like a path is cut to its last part.
    static func binaryName(_ name: String) -> String {
        redact(String(name.split(separator: "/").last ?? Substring(name)))
    }
}

/// The reports kept on this Mac, newest first, at most `limit`.
public struct CrashReportLog: Codable, Sendable, Equatable {
    public static let limit = 20
    public private(set) var reports: [CrashReport] = []

    public init(reports: [CrashReport] = []) {
        self.reports = Array(reports.sorted { $0.date > $1.date }.prefix(Self.limit))
    }

    public mutating func add(_ new: [CrashReport]) {
        self = CrashReportLog(reports: new + reports)
    }

    public mutating func clear() { reports = [] }

    public func report(_ key: String?) -> CrashReport? {
        guard let key, !key.isEmpty else { return reports.first }
        if key.count <= 3, let number = Int(key), number >= 1, number <= reports.count { return reports[number - 1] }
        return reports.first { $0.id.uuidString.lowercased().hasPrefix(key.lowercased()) }
    }
}
