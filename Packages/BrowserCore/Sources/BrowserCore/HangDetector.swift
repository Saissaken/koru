import Foundation

/// Turns the watchdog's pings into freeze reports. About once a second a background queue posts a
/// ping to the main thread; a ping that waited `threshold` or more means the main thread was busy
/// that long. Pings posted during one freeze all arrive late when it ends: only the first counts.
public struct HangDetector: Sendable {
    /// Shorter waits aren't reported; macOS also counts a hang from about here.
    public static let threshold: TimeInterval = 0.5
    /// At most this many live reports a launch, so a stuck page can't fill the log.
    public static let maxReportsPerLaunch = 10

    private var lastFreezeEnd: TimeInterval = -.infinity
    public private(set) var reported = 0

    public init() {}

    /// - Parameters:
    ///   - sentAt: when the ping was posted, in seconds on a monotonic clock.
    ///   - handledAt: when the main thread ran it, on the same clock.
    /// - Returns: how long the main thread was frozen, when it's a new freeze worth a report.
    public mutating func observe(sentAt: TimeInterval, handledAt: TimeInterval) -> TimeInterval? {
        let waited = handledAt - sentAt
        guard waited >= Self.threshold, sentAt > lastFreezeEnd else { return nil }
        lastFreezeEnd = handledAt
        guard reported < Self.maxReportsPerLaunch else { return nil }
        reported += 1
        return waited
    }

    /// A report for the crash report log. It has no call stack: macOS's own hang report, with
    /// one, arrives a day later through MetricKit.
    public static func report(duration: TimeInterval, after command: String?, appVersion: String, osVersion: String, date: Date = Date()) -> CrashReport {
        var summary = "Freeze " + String(format: "%.1f s", duration)
        if let command { summary += " after \(command)" }
        return CrashReport(date: date, kind: .hang, appVersion: appVersion, osVersion: osVersion,
                           summary: CrashReportRedactor.redact(summary), frames: [])
    }
}
