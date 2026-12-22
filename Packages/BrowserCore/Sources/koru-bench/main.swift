// koru-bench: times the core's hot paths and checks them against a baseline.
//
//   koru-bench run [--output report.json] [--filter name] [--baseline baseline.json]
//       with a baseline, a flow that looks slower is timed twice more and keeps the middle of its three runs
//   koru-bench compare report.json baseline.json [--summary summary.md] [--tolerance 1.5]
//   koru-bench baseline report.json baseline.json     write the report as the new baseline
//
// Build it in release mode: `swift run -c release koru-bench run`. See docs/PERFORMANCE.md.

import BrowserCore
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

func option(_ name: String, in arguments: [String]) -> String? {
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
    return arguments[index + 1]
}

func read(_ path: String) -> Data {
    guard let data = FileManager.default.contents(atPath: path) else { fail("Can't read \(path)") }
    return data
}

func write(_ data: Data, to path: String) {
    do { try data.write(to: URL(fileURLWithPath: path), options: .atomic) } catch { fail("Can't write \(path): \(error)") }
}

let arguments = Array(CommandLine.arguments.dropFirst())

switch arguments.first {
case "run":
    let filter = option("--filter", in: arguments)
    var metrics = [PerformanceCalibration.measure(suite: "core")]
    print("core.calibration: median \(metrics[0].median) ms")
    let benchmarks = CoreBenchmarks.all.filter { benchmark in filter.map { benchmark.name.contains($0) } ?? true }
    for benchmark in benchmarks {
        let metric = benchmark.run()
        metrics.append(metric)
        print("\(metric.name): median \(metric.median) \(metric.unit.rawValue), p95 \(metric.p95)")
    }
    var environment = ["cores": String(ProcessInfo.processInfo.activeProcessorCount)]
    #if os(Linux)
    environment["os"] = "linux"
    #else
    environment["os"] = "macos"
    #endif
    var report = PerformanceReport(suite: "core", metrics: metrics, environment: environment)
    if let path = option("--baseline", in: arguments) {
        let baseline = FileManager.default.contents(atPath: path).flatMap { try? PerformanceBaseline.decode($0) } ?? PerformanceBaseline()
        let tolerance = option("--tolerance", in: arguments).flatMap(Double.init) ?? 1.5
        report = report.confirmingRegressions(against: baseline, tolerance: tolerance) { name in
            guard let benchmark = benchmarks.first(where: { $0.name == name }) else { return nil }
            let again = benchmark.run()
            print("\(name): slower than its baseline, timed again: median \(again.median) \(again.unit.rawValue)")
            return again
        }
    }
    if let output = option("--output", in: arguments) {
        do { write(try report.encoded(), to: output) } catch { fail("\(error)") }
    }

case "compare":
    guard arguments.count >= 3 else { fail("usage: koru-bench compare report.json baseline.json") }
    do {
        let report = try JSONDecoder().decode(PerformanceReport.self, from: read(arguments[1]))
        let baselineData = FileManager.default.contents(atPath: arguments[2])
        let baseline = try baselineData.map(PerformanceBaseline.decode) ?? PerformanceBaseline()
        let tolerance = option("--tolerance", in: arguments).flatMap(Double.init) ?? 1.5
        let comparison = PerformanceComparison(report: report, baseline: baseline, tolerance: tolerance)
        let table = comparison.markdown(title: "Performance: \(report.suite)")
        print(table)
        if let summary = option("--summary", in: arguments) { write(Data(table.utf8), to: summary) }
        for row in comparison.regressions {
            print("::error::\(row.metric.name) got slower: \(row.metric.median) \(row.metric.unit.rawValue), baseline \(row.baseline ?? 0)")
        }
        exit(comparison.passed ? 0 : 1)
    } catch {
        fail("\(error)")
    }

case "baseline":
    guard arguments.count >= 3 else { fail("usage: koru-bench baseline report.json baseline.json") }
    do {
        let report = try JSONDecoder().decode(PerformanceReport.self, from: read(arguments[1]))
        let previous = FileManager.default.contents(atPath: arguments[2]).flatMap { try? PerformanceBaseline.decode($0) }
        write(try report.baseline(keeping: previous).encoded(), to: arguments[2])
    } catch {
        fail("\(error)")
    }

default:
    fail("usage: koru-bench run | compare | baseline (see docs/PERFORMANCE.md)")
}
