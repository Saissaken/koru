import Foundation

// Measures the flows in docs/PERFORMANCE.md and compares them with a committed baseline.
// The same report format is written by `koru-bench` (core, Linux) and by the app's
// `-Benchmark YES` run (macOS), so CI checks both the same way.

/// What a metric counts. Every metric is "lower is better".
public enum PerformanceUnit: String, Codable, Sendable {
    case milliseconds = "ms"
    case megabytes = "MB"
    /// Mistakes in a fixed set, like the misses of a quality check or requests the on-device model planned wrong.
    case count

    /// Differences smaller than this are noise, whatever the ratio.
    public var noiseFloor: Double {
        switch self {
        case .milliseconds: 0.5
        case .megabytes: 8
        case .count: 1
        }
    }
}

/// One measured flow: every sample, and the numbers CI compares.
public struct PerformanceMetric: Codable, Sendable, Equatable {
    public var name: String
    public var unit: PerformanceUnit
    public var median: Double
    public var p95: Double
    public var min: Double
    public var samples: Int

    public init(name: String, unit: PerformanceUnit = .milliseconds, values: [Double]) {
        precondition(!values.isEmpty, "a metric needs at least one sample")
        let sorted = values.sorted()
        self.name = name
        self.unit = unit
        self.median = Self.percentile(sorted, 0.5)
        self.p95 = Self.percentile(sorted, 0.95)
        self.min = sorted[0]
        self.samples = values.count
    }

    /// Linear interpolation between closest ranks; `sorted` must be ascending.
    static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard sorted.count > 1 else { return sorted[0] }
        let rank = p * Double(sorted.count - 1)
        let low = Int(rank.rounded(.down))
        let high = Swift.min(low + 1, sorted.count - 1)
        return sorted[low] + (sorted[high] - sorted[low]) * (rank - Double(low))
    }
}

/// Everything one run measured.
public struct PerformanceReport: Codable, Sendable, Equatable {
    public var suite: String
    public var metrics: [PerformanceMetric]
    /// Machine and build, for reading results later. Not compared.
    public var environment: [String: String]

    public init(suite: String, metrics: [PerformanceMetric] = [], environment: [String: String] = [:]) {
        self.suite = suite
        self.metrics = metrics
        self.environment = environment
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// The baseline this report would become, with the tolerances of `previous` kept.
    public func baseline(keeping previous: PerformanceBaseline? = nil) -> PerformanceBaseline {
        var budgets: [String: PerformanceBaseline.Budget] = [:]
        for metric in metrics {
            budgets[metric.name] = .init(median: metric.median, unit: metric.unit, tolerance: previous?.metrics[metric.name]?.tolerance)
        }
        return PerformanceBaseline(metrics: budgets)
    }
}

/// The committed numbers a run must stay close to (`benchmarks/*.json`).
public struct PerformanceBaseline: Codable, Sendable, Equatable {
    public struct Budget: Codable, Sendable, Equatable {
        public var median: Double
        public var unit: PerformanceUnit
        /// How many times slower the median may get before CI fails. Nil: the run's default.
        public var tolerance: Double?

        public init(median: Double, unit: PerformanceUnit = .milliseconds, tolerance: Double? = nil) {
            self.median = median
            self.unit = unit
            self.tolerance = tolerance
        }
    }

    public var metrics: [String: Budget]

    public init(metrics: [String: Budget] = [:]) {
        self.metrics = metrics
    }

    public static func decode(_ data: Data) throws -> PerformanceBaseline {
        try JSONDecoder().decode(PerformanceBaseline.self, from: data)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}

/// A report checked against a baseline.
public struct PerformanceComparison: Sendable, Equatable {
    public enum Status: String, Sendable {
        case ok, regressed, improved
        /// Not in the baseline yet: reported, never a failure.
        case new
    }

    public struct Row: Sendable, Equatable {
        public var metric: PerformanceMetric
        public var baseline: Double?
        public var status: Status
        public var ratio: Double? { baseline.flatMap { $0 > 0 ? metric.median / $0 : nil } }
    }

    public var rows: [Row]
    /// Baseline metrics the run no longer measured. Reported so a renamed flow isn't lost silently.
    public var missing: [String]

    public var regressions: [Row] { rows.filter { $0.status == .regressed } }
    public var passed: Bool { regressions.isEmpty }

    /// How much slower this machine is than the one that made the baseline, from the
    /// `*.calibration` metric both measured. 1 when either lacks it. Applies to timings only.
    public var machineFactor: Double

    /// - Parameter tolerance: allowed slowdown when the baseline sets none (CI runners are noisy).
    public init(report: PerformanceReport, baseline: PerformanceBaseline, tolerance: Double = 1.5) {
        let calibration = report.metrics.first { $0.name.hasSuffix(PerformanceCalibration.suffix) }
        let reference = calibration.flatMap { baseline.metrics[$0.name] }
        let factor = calibration.flatMap { current in
            reference.flatMap { $0.median > 0 ? current.median / $0.median : nil }
        } ?? 1
        // Baselines only ever get looser: a calibration that ran fast doesn't mean the UI and WebKit
        // will (it misled by 0.6× on macOS runners), and a runner 3× slower is a broken one.
        let machine = Swift.min(Swift.max(factor, 1), 3)
        machineFactor = machine

        rows = report.metrics.map { metric in
            guard let budget = baseline.metrics[metric.name], budget.unit == metric.unit else {
                return Row(metric: metric, baseline: nil, status: .new)
            }
            let isCalibration = metric.name.hasSuffix(PerformanceCalibration.suffix)
            let expected = budget.median * (metric.unit == .milliseconds && !isCalibration ? machine : 1)
            let allowed = budget.tolerance ?? tolerance
            let delta = metric.median - expected
            let status: Status
            if isCalibration {
                status = .ok
            } else if metric.median > expected * allowed && delta > metric.unit.noiseFloor {
                status = .regressed
            } else if metric.median * allowed < expected && -delta > metric.unit.noiseFloor {
                status = .improved
            } else {
                status = .ok
            }
            return Row(metric: metric, baseline: expected, status: status)
        }
        let measured = Set(report.metrics.map(\.name))
        missing = baseline.metrics.keys.filter { !measured.contains($0) }.sorted()
    }

    /// A GitHub-flavored table for the job summary.
    public func markdown(title: String) -> String {
        var lines = ["### \(title)", ""]
        if machineFactor != 1 {
            lines += [String(format: "This machine is %.2f× the baseline machine; timing baselines are scaled by that.", machineFactor), ""]
        }
        lines += ["| Flow | Median | p95 | Baseline | Change | |", "|---|---:|---:|---:|---:|---|"]
        for row in rows {
            let unit = row.metric.unit.rawValue
            let baseline = row.baseline.map { "\(Self.format($0)) \(unit)" } ?? "–"
            let change = row.ratio.map { String(format: "%+.0f%%", ($0 - 1) * 100) } ?? "–"
            let mark = switch row.status {
            case .ok: "✓"
            case .regressed: "✗ slower"
            case .improved: "faster: update baseline"
            case .new: "new"
            }
            lines.append("| `\(row.metric.name)` | \(Self.format(row.metric.median)) \(unit) | \(Self.format(row.metric.p95)) \(unit) | \(baseline) | \(change) | \(mark) |")
        }
        if !missing.isEmpty {
            lines.append("")
            lines.append("Not measured any more: " + missing.map { "`\($0)`" }.joined(separator: ", "))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Short numbers for tables and logs: 3 significant digits or so.
    public static func format(_ value: Double) -> String {
        value >= 100 ? String(format: "%.0f", value) : value >= 10 ? String(format: "%.1f", value) : String(format: "%.2f", value)
    }
}

/// A fixed piece of work, timed in every run next to the real flows, so a slower or faster CI
/// machine doesn't read as a regression or an improvement. It mixes what the app's hot paths do:
/// string folding, sorting, hashing and JSON.
public enum PerformanceCalibration {
    /// Metric names ending in this are the calibration, like `core.calibration`.
    public static let suffix = ".calibration"

    private struct Item: Codable {
        var id: Int
        var title: String
        var tags: [String]
    }

    public static func work() {
        var items: [Item] = []
        items.reserveCapacity(2000)
        for i in 0..<2000 {
            let title = "Élément \(i * 7919 % 2003) — Résumé \(i)"
            items.append(Item(id: i, title: title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil), tags: ["t\(i % 13)", "u\(i % 7)"]))
        }
        items.sort { $0.title < $1.title }
        var counts: [String: Int] = [:]
        for item in items { for tag in item.tags { counts[tag, default: 0] += 1 } }
        if let data = try? JSONEncoder().encode(items) { _ = try? JSONDecoder().decode([Item].self, from: data) }
        precondition(counts.count == 20)
    }

    /// The calibration metric for a suite, like `core.calibration`.
    public static func measure(suite: String) -> PerformanceMetric {
        PerformanceMetric(name: suite + suffix, values: Stopwatch.milliseconds(iterations: 15, warmup: 3, work))
    }
}

/// Times synchronous work with a monotonic clock.
public enum Stopwatch {
    /// Runs `body` `warmup` times unmeasured, then `iterations` times, and returns each run in milliseconds.
    public static func milliseconds(iterations: Int, warmup: Int = 2, _ body: () throws -> Void) rethrows -> [Double] {
        for _ in 0..<warmup { try body() }
        var values: [Double] = []
        values.reserveCapacity(iterations)
        let clock = ContinuousClock()
        for _ in 0..<iterations {
            let start = clock.now
            try body()
            values.append((clock.now - start).milliseconds)
        }
        return values
    }
}

extension Duration {
    public var milliseconds: Double {
        let (seconds, attoseconds) = components
        return Double(seconds) * 1000 + Double(attoseconds) / 1e15
    }
}

extension PerformanceReport {
    /// Measures each flow that looks slower than its baseline again, up to `attempts` more times,
    /// and keeps its fastest run. A shared runner slows down for seconds at a time, after the
    /// calibration already ran: main went red at +116% on code that hadn't changed. A real
    /// regression is slow every time, so it still fails. `remeasure` times one flow by name.
    public func confirmingRegressions(
        against baseline: PerformanceBaseline,
        tolerance: Double,
        attempts: Int = 2,
        remeasure: (String) -> PerformanceMetric?
    ) -> PerformanceReport {
        var report = self
        for _ in 0..<attempts {
            let suspects = PerformanceComparison(report: report, baseline: baseline, tolerance: tolerance).regressions.map(\.metric.name)
            if suspects.isEmpty { break }
            for name in suspects {
                guard let index = report.metrics.firstIndex(where: { $0.name == name }),
                      let again = remeasure(name), again.median < report.metrics[index].median else { continue }
                report.metrics[index] = again
            }
        }
        return report
    }
}
