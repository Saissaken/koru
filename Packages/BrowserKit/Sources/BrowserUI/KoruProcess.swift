import AppKit
import Darwin
import Foundation

/// A Koru that opens in place of another (`app.reset`, `updates.rollback`) waits here until the
/// other has quit, so the two never share the same files.
@MainActor
enum KoruProcess {
    /// False when that Koru still runs after `timeout`.
    static func waitUntilQuit(_ processID: Int32?, timeout: TimeInterval = 20) -> Bool {
        guard let processID, processID > 0 else { return true }
        let deadline = Date.now.addingTimeInterval(timeout)
        while isKoruRunning(processID) {
            guard Date.now < deadline else { return false }
            usleep(50_000)
        }
        return true
    }

    /// Asks the kernel first, then whether it's Koru: another app may have that number by now.
    static func isKoruRunning(_ processID: Int32) -> Bool {
        // The sandbox may refuse the signal (EPERM) to a process that is there.
        guard processID != getpid(), kill(processID, 0) == 0 || errno == EPERM else { return false }
        return NSRunningApplication(processIdentifier: processID)?.bundleIdentifier == Bundle.main.bundleIdentifier
    }
}
