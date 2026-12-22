#if DEBUG
import AppKit
import BrowserCore
import Darwin
import Foundation

/// `updates.rollback`'s handover for real: the Koru put back waits until the one going away has quit.
/// Only alone (`-SmokeOnly rollbackHandover`) and only on CI: it opens other Korus and leaves them open.
extension SmokeTest {
    static func checkRollbackHandover() async throws {
        guard ProcessInfo.processInfo.environment["CI"] != nil else {
            throw Failure(description: "rollbackHandover opens other Korus, so it only runs on CI")
        }
        let leaving = try await openKoru()
        try await waitUntil("a Koru that plays the one going away opens") { leaving.isFinishedLaunching }
        let probe = try await sayWhatLaunchArgumentsDo(leaving: leaving)
        let known = Set([leaving.processIdentifier, probe.processIdentifier])

        // A sandboxed Koru can't quit another one, so the one going away stays: the Koru put back
        // waits for it until its 20 seconds are up, and only then opens.
        let storage = BrowserApplication.storageDirectory()
        let handover = storage.appendingPathComponent(UpdateRollback.handoverFileName)
        try UpdateRollback.handOver(from: leaving.processIdentifier, in: storage)
        let started = ContinuousClock.now
        let opening = Task { @MainActor in
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
            say("  · opening the Koru put back returned after \(ContinuousClock.now - started)")
        }
        try await waitUntil("the Koru put back reads the handover", timeout: .seconds(15)) {
            !FileManager.default.fileExists(atPath: handover.path)
        }
        try await Task.sleep(for: .seconds(3))
        let waiting = korus().filter { !known.contains($0.processIdentifier) }
        say("  · Korus opening besides the one going away: \(waiting.count)")
        try expect(!waiting.isEmpty && waiting.allSatisfy { !$0.isFinishedLaunching }, "it waits while the one going away still runs")
        try await waitUntil("it opens when its wait is up", timeout: .seconds(40)) {
            korus().contains { !known.contains($0.processIdentifier) && $0.isFinishedLaunching }
        }
        let waited = ContinuousClock.now - started
        say("  · the Koru put back opened after \(waited)")
        try expect(waited > .seconds(15), "it waited for the one going away, not just for its own launch")
        await opening.value
    }

    /// Why the handover is a file: says what macOS does with the way it was done before, a launch
    /// argument with the process id, and a signal to see whether that process still runs.
    private static func sayWhatLaunchArgumentsDo(leaving: NSRunningApplication) async throws -> NSRunningApplication {
        let signal = kill(leaving.processIdentifier, 0)
        let signalError = errno
        say("  · kill(pid, 0) on another Koru from a sandboxed one: \(signal == 0 ? "allowed" : "refused, errno \(signalError)")")
        let probe = try await openKoru(arguments: ["--koru-argument-check", "42"])
        let received = launchArguments(of: probe.processIdentifier)
        say("  · launch arguments that reach a Koru opened by a sandboxed one: \(received.map { "\($0)" } ?? "unreadable")")
        return probe
    }

    /// Opens another Koru and returns it once macOS lists it.
    private static func openKoru(arguments: [String] = []) async throws -> NSRunningApplication {
        let before = Set(korus().map(\.processIdentifier))
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = false
        configuration.arguments = arguments
        _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        var opened: NSRunningApplication?
        try await waitUntil("another Koru opens") {
            opened = korus().first { !before.contains($0.processIdentifier) }
            return opened != nil
        }
        guard let opened else { throw Failure(description: "another Koru opens") }
        return opened
    }

    /// The other Korus that run, not this one.
    private static func korus() -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "Koru")
            .filter { $0.processIdentifier != getpid() && !$0.isTerminated }
    }

    /// A process's arguments as the kernel has them (`KERN_PROCARGS2`): argc, the executable's
    /// path, padding, then each argument. Nil when the sandbox doesn't let Koru read them.
    private static func launchArguments(of processID: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, processID]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        let count = buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }
        while index < size, buffer[index] == 0 { index += 1 }
        var arguments: [String] = []
        while arguments.count < count, index < size {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            arguments.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }
        return arguments
    }
}
#endif
