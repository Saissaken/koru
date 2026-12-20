import Foundation
import Testing
@testable import BrowserCore

@Suite struct PerformanceTests {
    func report(_ metrics: (String, Double, PerformanceUnit)...) -> PerformanceReport {
        PerformanceReport(suite: "test", metrics: metrics.map { PerformanceMetric(name: $0.0, unit: $0.2, values: [$0.1]) })
    }

    @Test func statisticsFromSamples() {
        let metric = PerformanceMetric(name: "m", values: [5, 1, 4, 2, 3])
        #expect(metric.median == 3)
        #expect(metric.min == 1)
        #expect(abs(metric.p95 - 4.8) < 0.0001)
        #expect(metric.samples == 5)
        #expect(PerformanceMetric(name: "one", values: [7]).p95 == 7)
        #expect(PerformanceMetric(name: "even", values: [1, 2, 3, 4]).median == 2.5)
    }

    @Test func slowerThanToleranceFails() {
        let baseline = PerformanceBaseline(metrics: ["a": .init(median: 10), "b": .init(median: 10, tolerance: 3)])
        let comparison = PerformanceComparison(report: report(("a", 16, .milliseconds), ("b", 25, .milliseconds)), baseline: baseline)
        #expect(comparison.rows.map(\.status) == [.regressed, .ok])
        #expect(!comparison.passed)
        #expect(comparison.regressions.map(\.metric.name) == ["a"])
    }

    @Test func aSlowFlowIsTimedAgainAndKeepsItsMiddleRun() {
        let baseline = PerformanceBaseline(metrics: ["noisy": .init(median: 2), "slow": .init(median: 2), "fine": .init(median: 2)])
        let first = report(("noisy", 4.3, .milliseconds), ("slow", 5, .milliseconds), ("fine", 2.1, .milliseconds))
        var asked: [String] = []
        var slowRuns: [Double] = [3.1, 5.5]
        let confirmed = first.confirmingRegressions(against: baseline, tolerance: 1.5) { name in
            asked.append(name)
            let value = name == "noisy" ? 2.2 : slowRuns.removeFirst()
            return PerformanceMetric(name: name, values: [value])
        }
        // One slow run out of three is the runner; slow in two of three is a regression, even
        // when one run came in under the limit.
        #expect(asked == ["noisy", "noisy", "slow", "slow"])
        #expect(confirmed.metrics.map(\.median) == [2.2, 5, 2.1])
        let comparison = PerformanceComparison(report: confirmed, baseline: baseline)
        #expect(comparison.regressions.map(\.metric.name) == ["slow"])
    }

    @Test func noiseBelowTheFloorNeverFails() {
        // 3x slower, but only 0.2 ms: timer noise, not a regression.
        let baseline = PerformanceBaseline(metrics: ["tiny": .init(median: 0.1), "mem": .init(median: 100, unit: .megabytes)])
        let comparison = PerformanceComparison(report: report(("tiny", 0.3, .milliseconds), ("mem", 106, .megabytes)), baseline: baseline, tolerance: 1.05)
        #expect(comparison.passed)
    }

    @Test func fasterIsReportedAndNewOrMissingFlowsDontFail() {
        let baseline = PerformanceBaseline(metrics: ["fast": .init(median: 100), "gone": .init(median: 1)])
        let comparison = PerformanceComparison(report: report(("fast", 20, .milliseconds), ("fresh", 5, .milliseconds)), baseline: baseline)
        #expect(comparison.rows.map(\.status) == [.improved, .new])
        #expect(comparison.missing == ["gone"])
        #expect(comparison.passed)
        let table = comparison.markdown(title: "Core")
        #expect(table.contains("| `fast` | 20.0 ms |"))
        #expect(table.contains("update baseline"))
        #expect(table.contains("`gone`"))
    }

    @Test func unitMismatchCountsAsNew() {
        let baseline = PerformanceBaseline(metrics: ["x": .init(median: 1, unit: .megabytes)])
        #expect(PerformanceComparison(report: report(("x", 50, .milliseconds)), baseline: baseline).rows.first?.status == .new)
    }

    @Test func baselineRoundTripsAndKeepsTolerances() throws {
        let previous = PerformanceBaseline(metrics: ["a": .init(median: 1, tolerance: 2.5)])
        let next = report(("a", 4, .milliseconds), ("b", 2, .megabytes)).baseline(keeping: previous)
        #expect(next.metrics["a"] == PerformanceBaseline.Budget(median: 4, tolerance: 2.5))
        #expect(next.metrics["b"] == PerformanceBaseline.Budget(median: 2, unit: .megabytes))
        #expect(try PerformanceBaseline.decode(next.encoded()) == next)
        let decoded = try JSONDecoder().decode(PerformanceReport.self, from: report(("a", 1, .milliseconds)).encoded())
        #expect(decoded.metrics.first?.name == "a")
    }

    @Test func slowerMachineScalesTimingBaselines() {
        let baseline = PerformanceBaseline(metrics: [
            "core.calibration": .init(median: 10),
            "flow": .init(median: 100),
            "mem": .init(median: 100, unit: .megabytes),
        ])
        // The whole machine is 1.5x slower: the flow at 1.5x is fine, the memory isn't scaled.
        let slower = PerformanceComparison(
            report: report(("core.calibration", 15, .milliseconds), ("flow", 160, .milliseconds), ("mem", 160, .megabytes)),
            baseline: baseline
        )
        #expect(slower.machineFactor == 1.5)
        #expect(slower.rows.map(\.status) == [.ok, .ok, .regressed])
        #expect(slower.rows[1].baseline == 150)
        #expect(slower.markdown(title: "t").contains("1.50×"))

        // Same machine, slower code: fails.
        let regressed = PerformanceComparison(report: report(("core.calibration", 10, .milliseconds), ("flow", 160, .milliseconds)), baseline: baseline)
        #expect(regressed.machineFactor == 1)
        #expect(regressed.rows.map(\.status) == [.ok, .regressed])

        // A wildly different runner is clamped, so it can't hide everything.
        let wild = PerformanceComparison(report: report(("core.calibration", 100, .milliseconds)), baseline: baseline)
        #expect(wild.machineFactor == 3)

        // A faster calibration never tightens the baselines.
        let faster = PerformanceComparison(report: report(("core.calibration", 5, .milliseconds), ("flow", 140, .milliseconds)), baseline: baseline)
        #expect(faster.machineFactor == 1 && faster.rows[1].status == .ok)
    }

    @Test func calibrationWorkRuns() {
        let metric = PerformanceCalibration.measure(suite: "test")
        #expect(metric.name == "test.calibration" && metric.samples == 15)
    }

    @Test func stopwatchTimesEveryIteration() {
        var calls = 0
        let values = Stopwatch.milliseconds(iterations: 4, warmup: 1) { calls += 1 }
        #expect(values.count == 4 && calls == 5)
        #expect(values.allSatisfy { $0 >= 0 })
        #expect(Duration.milliseconds(1500).milliseconds == 1500)
    }
}
