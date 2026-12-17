import Foundation
import Testing
@testable import BrowserCore

@Suite struct CPUWatchTests {
    let start = Date(timeIntervalSince1970: 1_000)
    let tab = UUID()

    /// Feeds readings every 15 seconds, using `share` of a core each time, and collects the actions.
    func run(_ watch: inout CPUWatch, shares: [Double], from cpu: Double = 0, at offset: Double = 0) -> [(Double, CPUWatch.Action)] {
        var cpu = cpu
        var result: [(Double, CPUWatch.Action)] = []
        for (step, share) in shares.enumerated() {
            let time = offset + Double(step) * CPUWatch.interval
            if step > 0 { cpu += share * CPUWatch.interval }
            for action in watch.update([tab: cpu], now: start.addingTimeInterval(time)) { result.append((time, action)) }
        }
        return result
    }

    @Test func aBurningTabGetsANoticeThenSleeps() {
        var watch = CPUWatch()
        let actions = run(&watch, shares: Array(repeating: 1.0, count: 12))
        #expect(actions.map(\.1) == [.notice(tab), .sleep(tab)])
        #expect(actions.map(\.0) == [30, 150])
    }

    @Test func aQuietTabIsLeftAlone() {
        var watch = CPUWatch()
        #expect(run(&watch, shares: Array(repeating: 0.2, count: 20)).isEmpty)
    }

    @Test func calmingDownStartsOver() {
        var watch = CPUWatch()
        // Burns, gets the notice at 30 s, calms down at 60 s, burns again: a new notice 30 s later.
        let actions = run(&watch, shares: [1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1])
        #expect(actions.map(\.0) == [30, 90])
        #expect(actions.map(\.1) == [.notice(tab), .notice(tab)])
    }

    @Test func aTabMissingFromTheReadingsStartsOver() {
        var watch = CPUWatch()
        _ = run(&watch, shares: [1, 1, 1])
        // Opened: off the readings for one round, so it gets a notice of its own again, not a sleep.
        #expect(watch.update([:], now: start.addingTimeInterval(45)).isEmpty)
        let actions = run(&watch, shares: [1, 1, 1], from: 100, at: 60)
        #expect(actions.map(\.0) == [90])
        #expect(actions.map(\.1) == [.notice(tab)])
    }

    @Test func aSparedTabIsLeftAloneUntilItCalmsDown() {
        var watch = CPUWatch()
        let first = run(&watch, shares: [1, 1, 1])
        #expect(first.map(\.1) == [.notice(tab)])
        watch.spare(tab)
        #expect(run(&watch, shares: Array(repeating: 1.0, count: 12), from: 45, at: 45).isEmpty)
    }

    @Test func aNewProcessDoesNotCountAsBurning() {
        var watch = CPUWatch()
        _ = watch.update([tab: 500], now: start)
        #expect(watch.update([tab: 1], now: start.addingTimeInterval(15)).isEmpty)
        #expect(watch.update([tab: 2], now: start.addingTimeInterval(30)).isEmpty)
    }

    @Test func sharedProcessesBlameNoTab() {
        let (a, b, c) = (UUID(), UUID(), UUID())
        #expect(CPUWatch.ownProcesses([a: 1, b: 1, c: 2]) == [c])
    }
}
