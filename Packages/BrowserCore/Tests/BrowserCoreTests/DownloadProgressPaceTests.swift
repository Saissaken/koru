import Foundation
import Testing
@testable import BrowserCore

@Suite struct DownloadProgressPaceTests {
    @Test func firstReportPasses() {
        var pace = DownloadProgressPace()
        let first = pace.passes(at: 100)
        #expect(first)
    }

    @Test func reportsCloserThanTheIntervalAreDropped() {
        var pace = DownloadProgressPace()
        var passed = 0
        // 200 reports a second for 2 seconds.
        for tick in 0..<400 where pace.passes(at: 100 + Double(tick) * 0.005) { passed += 1 }
        #expect(passed == 8)
    }

    @Test func completeReportAlwaysPasses() {
        var pace = DownloadProgressPace()
        _ = pace.passes(at: 100)
        let early = pace.passes(at: 100.01)
        let done = pace.passes(at: 100.02, complete: true)
        #expect(!early)
        #expect(done)
    }

    @Test func clockGoingBackDoesNotStopReports() {
        var pace = DownloadProgressPace()
        _ = pace.passes(at: 100)
        let backwards = pace.passes(at: 50)
        #expect(backwards)
    }
}
