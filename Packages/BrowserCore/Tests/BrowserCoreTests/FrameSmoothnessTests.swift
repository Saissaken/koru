import Testing
@testable import BrowserCore

@Suite struct FrameSmoothnessTests {
    let period = 1000.0 / 60

    @Test func everyFrameOnTimeIsSmooth() {
        let smoothness = FrameSmoothness(intervals: Array(repeating: period, count: 60), period: period)
        #expect(smoothness.frames == 60)
        #expect(smoothness.framesDropped == 0)
        #expect(smoothness.hitchMillisecondsPerSecond == 0)
    }

    @Test func jitterUnderHalfAPeriodIsNoHitch() {
        let smoothness = FrameSmoothness(intervals: [period, period * 1.4, period * 0.6, period], period: period)
        #expect(smoothness.framesDropped == 0)
        #expect(smoothness.hitchMillisecondsPerSecond == 0)
    }

    @Test func aLongFrameCountsTheRefreshesItMissed() {
        // 59 frames on time and one that took three refreshes: two dropped, 33.3 ms of hitch in
        // 1.03 s of scrolling.
        let intervals = Array(repeating: period, count: 59) + [period * 3]
        let smoothness = FrameSmoothness(intervals: intervals, period: period)
        #expect(smoothness.framesDropped == 2)
        let seconds = intervals.reduce(0, +) / 1000
        #expect(abs(smoothness.hitchMillisecondsPerSecond - period * 2 / seconds) < 0.001)
    }

    @Test func noFramesIsNoHitch() {
        let smoothness = FrameSmoothness(intervals: [], period: period)
        #expect(smoothness.frames == 0)
        #expect(smoothness.hitchMillisecondsPerSecond == 0)
    }
}
