import Foundation
import os

/// Where a flow spends its time: each part is an os_signpost interval (subsystem
/// com.saissaken.koru, the flow's category) for Instruments, and while the benchmark records,
/// a total per part that it logs (docs/PERFORMANCE.md).
@MainActor
public final class FlowTrace {
    public struct Part: Sendable {
        public let name: String
        public let milliseconds: Double
        public let count: Int
        /// The longest single time, to tell one long stall from many short ones.
        public let longest: Double
    }

    /// Putting tabs to sleep.
    public static let hibernation = FlowTrace(category: "Hibernation")
    /// Opening a page in a new tab, from the command until the page has loaded.
    public static let newTab = FlowTrace(category: "NewTab")

    private let signposter: OSSignposter
    /// Totals by part while recording; nil the rest of the time, so nothing is kept.
    private var totals: [String: (milliseconds: Double, count: Int, longest: Double)]?

    private init(category: String) {
        signposter = OSSignposter(subsystem: "com.saissaken.koru", category: category)
    }

    public var isRecording: Bool { totals != nil }

    public func startRecording() { totals = [:] }

    /// The totals so far, the largest first.
    public func recorded() -> [Part] {
        (totals ?? [:]).map { Part(name: $0.key, milliseconds: $0.value.milliseconds, count: $0.value.count, longest: $0.value.longest) }
            .sorted { $0.milliseconds > $1.milliseconds }
    }

    public func stopRecording() { totals = nil }

    /// Work done on the main thread.
    public func measure<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
        let interval = signposter.beginInterval(name, id: signposter.makeSignpostID())
        let start = ContinuousClock.now
        defer {
            signposter.endInterval(name, interval)
            add("\(name)", ContinuousClock.now - start)
        }
        return try body()
    }

    /// A wait, mostly for a web content process; the main thread is free meanwhile.
    public func measureWait<T>(_ name: StaticString, _ body: () async -> T) async -> T {
        let interval = signposter.beginInterval(name, id: signposter.makeSignpostID())
        let start = ContinuousClock.now
        let result = await body()
        signposter.endInterval(name, interval)
        add("\(name)", ContinuousClock.now - start)
        return result
    }

    /// A part timed elsewhere, like the run loop's own work, which has no call to wrap.
    public func add(_ name: String, _ duration: Duration) {
        guard totals != nil else { return }
        let parts = duration.components
        let milliseconds = Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
        let old = totals?[name] ?? (0, 0, 0)
        totals?[name] = (old.milliseconds + milliseconds, old.count + 1, max(old.longest, milliseconds))
    }
}
