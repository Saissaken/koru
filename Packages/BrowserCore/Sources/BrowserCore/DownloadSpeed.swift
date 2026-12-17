import Foundation

/// How fast each running download goes, from its progress reports, and how long it has left.
/// The rate is smoothed, so one slow or fast moment doesn't make the estimate jump. Nothing ticks:
/// it only changes when a download reports progress.
public struct DownloadSpeedometer: Equatable, Sendable {
    struct Sample: Equatable, Sendable {
        var bytes: Int64
        var at: Date
        /// Bytes per second, smoothed. Nil until two reports far enough apart.
        var rate: Double?
    }

    /// Reports closer together than this are folded into the next one: a rate over a few
    /// milliseconds is mostly noise.
    static let minimumInterval: TimeInterval = 0.5
    /// How much the newest measure counts. Lower is steadier but slower to follow a real change.
    static let smoothing = 0.2
    /// A download that hasn't been measured for this long has stalled: WebKit only reports when bytes
    /// arrive, so its last speed would otherwise promise a time left that never comes.
    public static let staleAfter: TimeInterval = 5

    private(set) var samples: [Download.ID: Sample] = [:]

    public init() {}

    /// Takes the list's progress at `now`. Downloads that ended are forgotten; one that started
    /// over (fewer bytes than before) measures again from scratch.
    public mutating func record(_ list: DownloadList, at now: Date = Date()) {
        var next: [Download.ID: Sample] = [:]
        for item in list.active {
            guard let last = samples[item.id], item.receivedBytes >= last.bytes, now >= last.at else {
                next[item.id] = Sample(bytes: item.receivedBytes, at: now)
                continue
            }
            let elapsed = now.timeIntervalSince(last.at)
            guard elapsed >= Self.minimumInterval else {
                next[item.id] = last
                continue
            }
            let measured = Double(item.receivedBytes - last.bytes) / elapsed
            let rate = last.rate.map { $0 + Self.smoothing * (measured - $0) } ?? measured
            next[item.id] = Sample(bytes: item.receivedBytes, at: now, rate: rate)
        }
        samples = next
    }

    /// Smoothed bytes per second, or nil before there's enough to tell.
    public func bytesPerSecond(_ id: Download.ID) -> Double? { samples[id]?.rate }

    /// When the download was last measured, so the panel can look again once it may have stalled.
    public func measuredAt(_ id: Download.ID) -> Date? { samples[id]?.at }

    /// Seconds left at `now`, rounded so the text doesn't flicker: to 5 seconds under a minute, to the
    /// minute after. Nil when the size or the speed isn't known, the download isn't running, or it
    /// has stalled (nothing measured for `staleAfter`).
    public func timeLeft(for item: Download, at now: Date) -> TimeInterval? {
        guard item.isActive, let total = item.totalBytes, total > 0, let sample = samples[item.id],
              now.timeIntervalSince(sample.at) < Self.staleAfter,
              let rate = sample.rate, rate > 0 else { return nil }
        return Self.rounded(Double(max(0, total - item.receivedBytes)) / rate)
    }

    static func rounded(_ seconds: Double) -> TimeInterval {
        guard seconds.isFinite else { return 0 }
        if seconds < 60 { return max(5, (seconds / 5).rounded(.up) * 5) }
        return (seconds / 60).rounded(.up) * 60
    }
}
