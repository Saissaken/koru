import AppKit
import BrowserCore
import Foundation
import MetricKit

/// Keeps MetricKit's crash and hang diagnostics on this Mac, without addresses or page content,
/// and runs the `diagnostics.*` commands. Nothing leaves the Mac unless the person opens a report
/// as a GitHub issue and submits it. See SECURITY.md, "Crash reports".
@MainActor
final class CrashReporter: NSObject, MXMetricManagerSubscriber {
    private let store: JSONFileStore<CrashReportLog>
    private(set) var log: CrashReportLog
    private let watchdog = MainThreadWatchdog()

    init(directory: URL) {
        store = JSONFileStore(url: directory.appendingPathComponent("Diagnostics", isDirectory: true).appendingPathComponent("CrashReports.json"))
        log = store.load() ?? CrashReportLog()
        super.init()
        MXMetricManager.shared.add(self)
        // Diagnostics macOS collected while the app wasn't running to receive them.
        receive(MXMetricManager.shared.pastDiagnosticPayloads.map { $0.jsonRepresentation() })
    }

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let data = payloads.map { $0.jsonRepresentation() }
        Task { @MainActor [weak self] in self?.receive(data) }
    }

    /// Shows the reports in Settings › Privacy; set by `registerCommands(on:)`.
    private weak var model: BrowserModel?

    private func receive(_ payloads: [Data]) {
        let known = Set(log.reports.map { "\($0.date.timeIntervalSince1970) \($0.summary) \($0.frames.first ?? "")" })
        let new = payloads.flatMap { CrashReport.reports(fromMetricKit: $0) }
            .filter { !known.contains("\($0.date.timeIntervalSince1970) \($0.summary) \($0.frames.first ?? "")") }
        guard !new.isEmpty else { return }
        log.add(new)
        save()
    }

    /// A freeze the watchdog saw, kept with the MetricKit reports.
    func recordFreeze(_ duration: TimeInterval, after command: String?) {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        log.add([HangDetector.report(duration: duration, after: command, appVersion: version,
                                     osVersion: "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")])
        save()
    }

    private func save() {
        model?.crashReports = log.reports
        store.save(log, with: .shared)
    }

    func registerCommands(on model: BrowserModel) {
        watchdog.onFreeze = { [weak self, weak model] duration in
            self?.recordFreeze(duration, after: model?.lastCommand?.rawValue)
        }
        model.handle(.diagnosticsList) { [weak self] _ in
            guard let self else { throw CommandError.unavailable("Crash reports aren't available.") }
            guard !log.reports.isEmpty else { return CommandResult("No crash or hang reports. Freezes appear here right away; crashes a day later, when macOS delivers them.") }
            return try .json(log.reports.enumerated().map { Entry(number: $0.offset + 1, report: $0.element) })
        }
        model.handle(.diagnosticsShare) { [weak self, weak model] invocation in
            guard let self, let model else { throw CommandError.unavailable("Crash reports aren't available.") }
            let key = invocation.string("report")
            guard let report = log.report(key) else {
                throw CommandError.invalidValue("report", key ?? "")
            }
            guard let url = report.issueURL() else { throw CommandError.unavailable("Couldn't build the report link.") }
            model.openInNewTab(url)
            return CommandResult("Opened a new issue with the report. Read it, then submit it yourself if you want to share it.")
        }
        model.handle(.diagnosticsClear) { [weak self] _ in
            self?.log.clear()
            self?.save()
            return CommandResult("Deleted the crash reports.")
        }
        self.model = model
        model.crashReports = log.reports
    }

    /// What `diagnostics.list` shows for one report.
    private struct Entry: Encodable {
        var number: Int
        var id: String
        var date: Date
        var kind: String
        var summary: String
        var text: String

        init(number: Int, report: CrashReport) {
            self.number = number
            id = report.id.uuidString
            date = report.date
            kind = report.kind.rawValue
            summary = report.summary
            text = report.text
        }
    }
}
