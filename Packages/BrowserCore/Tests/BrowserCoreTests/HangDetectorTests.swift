import Foundation
import Testing
@testable import BrowserCore

@Suite struct HangDetectorTests {
    @Test func shortWaitsAreNotFreezes() {
        var detector = HangDetector()
        #expect(detector.observe(sentAt: 10, handledAt: 10.01) == nil)
        #expect(detector.observe(sentAt: 11, handledAt: 11.4) == nil)
    }

    @Test func oneFreezeIsReportedOnce() {
        var detector = HangDetector()
        // Main froze from 10 to 13: the pings sent at 10, 11 and 12 all run at 13.
        #expect(detector.observe(sentAt: 10, handledAt: 13) == 3)
        #expect(detector.observe(sentAt: 11, handledAt: 13) == nil)
        #expect(detector.observe(sentAt: 12, handledAt: 13) == nil)
        // A later freeze counts again.
        #expect(detector.observe(sentAt: 20, handledAt: 20.75) == 0.75)
    }

    @Test func reportsAreCappedPerLaunch() {
        var detector = HangDetector()
        for i in 0..<HangDetector.maxReportsPerLaunch {
            #expect(detector.observe(sentAt: Double(i * 10), handledAt: Double(i * 10) + 1) != nil)
        }
        #expect(detector.observe(sentAt: 1000, handledAt: 1001) == nil)
        #expect(detector.reported == HangDetector.maxReportsPerLaunch)
    }

    @Test func reportNamesDurationAndCommand() {
        let report = HangDetector.report(duration: 1.24, after: "tabs.open", appVersion: "1.0 (42)", osVersion: "macOS 26.1")
        #expect(report.kind == .hang)
        #expect(report.summary == "Freeze 1.2 s after tabs.open")
        #expect(report.frames.isEmpty)
        #expect(HangDetector.report(duration: 0.5, after: nil, appVersion: "1", osVersion: "26").summary == "Freeze 0.5 s")
    }
}
