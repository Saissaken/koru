import Foundation

/// How often a running download's progress reaches the download list. WebKit reports progress
/// for every few kilobytes, dozens to hundreds of times a second on a fast connection; each report
/// that got through would redraw the downloads panel, the progress ring and the Dock icon.
/// About 4 a second is as smooth as people can follow. The first report and the one that completes
/// the download always pass.
public struct DownloadProgressPace: Equatable, Sendable {
    /// Least time between two reports that pass, in seconds.
    public static let interval: TimeInterval = 0.25

    private var lastPassed: TimeInterval?

    public init() {}

    /// Whether a report at `now` (seconds on a steady clock, like the system uptime) goes on to the
    /// list. `complete`: the report has every byte.
    public mutating func passes(at now: TimeInterval, complete: Bool = false) -> Bool {
        if !complete, let lastPassed, now - lastPassed < Self.interval, now >= lastPassed { return false }
        lastPassed = now
        return true
    }
}
