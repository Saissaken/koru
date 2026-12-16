import AppKit
import BrowserCore
import Foundation
import os

/// Notices when the main thread freezes, right away, so a freeze shows in Crash Reports
/// (`diagnostics.list`) the same day, with the command that ran before it, and in Instruments as a
/// "Freeze" signpost. About once a second, while Koru is the active app, a background queue posts
/// a ping to the main thread and `HangDetector` turns late pings into reports. macOS's own hang
/// report, with the call stack, still arrives a day later through MetricKit.
@MainActor
final class MainThreadWatchdog {
    private let queue = DispatchQueue(label: "com.saissaken.koru.watchdog", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var detector = HangDetector()
    private var observers: [NSObjectProtocol] = []
    private let logger = Logger(subsystem: "com.saissaken.koru", category: "Freeze")
    private let signposter = OSSignposter(subsystem: "com.saissaken.koru", category: "Freeze")
    /// Called on the main thread with each new freeze: its length and the last command run.
    var onFreeze: ((TimeInterval) -> Void)?

    init() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.start() }
            },
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            },
        ]
        if NSApp?.isActive ?? false { start() }
    }

    /// Pings once a second; the half-second leeway lets macOS group the wakeup with others.
    func start() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(500))
        timer.setEventHandler { @Sendable [weak self] in
            guard let self else { return }
            let sent = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                let handled = ProcessInfo.processInfo.systemUptime
                MainActor.assumeIsolated { self.ping(sentAt: sent, handledAt: handled) }
            }
        }
        timer.activate()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    private func ping(sentAt: TimeInterval, handledAt: TimeInterval) {
        guard let duration = detector.observe(sentAt: sentAt, handledAt: handledAt) else { return }
        signposter.emitEvent("Freeze", "\(duration, format: .fixed(precision: 2)) s")
        logger.warning("Main thread froze for \(duration, format: .fixed(precision: 2)) s")
        onFreeze?(duration)
    }
}
