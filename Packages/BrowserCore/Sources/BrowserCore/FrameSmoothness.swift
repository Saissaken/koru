import Foundation

/// How smooth an animation or a scroll was, from the time between its frames (docs/PERFORMANCE.md).
/// A frame that took more than one and a half refresh periods is a hitch; a little jitter isn't.
public struct FrameSmoothness: Sendable, Equatable {
    /// Frames measured.
    public let frames: Int
    /// Refreshes that showed no new frame.
    public let framesDropped: Int
    /// Milliseconds of hitches per second of animation (Apple's hitch time ratio): under 5 feels
    /// smooth, 10 or more people notice.
    public let hitchMillisecondsPerSecond: Double

    /// - Parameters:
    ///   - intervals: milliseconds between one frame and the next.
    ///   - period: the display's refresh period in milliseconds, 16.7 at 60 Hz.
    public init(intervals: [Double], period: Double) {
        let period = max(period, 1)
        var dropped = 0
        var hitches = 0.0
        for interval in intervals where interval > period * 1.5 {
            dropped += Int((interval / period).rounded()) - 1
            hitches += interval - period
        }
        let seconds = intervals.reduce(0, +) / 1000
        frames = intervals.count
        framesDropped = dropped
        hitchMillisecondsPerSecond = seconds > 0 ? hitches / seconds : 0
    }
}
