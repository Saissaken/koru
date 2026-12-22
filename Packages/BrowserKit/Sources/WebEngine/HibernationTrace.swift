import Foundation
import os

/// Where putting tabs to sleep spends its time: each part is an os_signpost interval (subsystem
/// com.saissaken.koru, category Hibernation) for Instruments, and while the benchmark records,
/// a total per part that it logs (docs/PERFORMANCE.md).
@MainActor
public enum HibernationTrace {
    public struct Part: Sendable {
        public let name: String
        public let milliseconds: Double
        public let count: Int
    }

    private static let signposter = OSSignposter(subsystem: "com.saissaken.koru", category: "Hibernation")
    /// Totals by part while recording; nil the rest of the time, so nothing is kept.
    private static var totals: [String: (milliseconds: Double, count: Int)]?

    public static func startRecording() { totals = [:] }

    /// The totals so far, the largest first.
    public static func recorded() -> [Part] {
        (totals ?? [:]).map { Part(name: $0.key, milliseconds: $0.value.milliseconds, count: $0.value.count) }
            .sorted { $0.milliseconds > $1.milliseconds }
    }

    public static func stopRecording() { totals = nil }

    /// Work done on the main thread.
    public static func measure<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
        let interval = signposter.beginInterval(name, id: signposter.makeSignpostID())
        let start = ContinuousClock.now
        defer {
            signposter.endInterval(name, interval)
            add(name, ContinuousClock.now - start)
        }
        return try body()
    }

    /// A wait, mostly for a web content process; the main thread is free meanwhile.
    public static func measureWait<T>(_ name: StaticString, _ body: () async -> T) async -> T {
        let interval = signposter.beginInterval(name, id: signposter.makeSignpostID())
        let start = ContinuousClock.now
        let result = await body()
        signposter.endInterval(name, interval)
        add(name, ContinuousClock.now - start)
        return result
    }

    private static func add(_ name: StaticString, _ duration: Duration) {
        guard totals != nil else { return }
        let parts = duration.components
        let milliseconds = Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
        let key = "\(name)"
        let old = totals?[key] ?? (0, 0)
        totals?[key] = (old.milliseconds + milliseconds, old.count + 1)
    }
}
