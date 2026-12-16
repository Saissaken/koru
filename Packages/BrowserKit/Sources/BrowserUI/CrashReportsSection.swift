import BrowserCore
import SwiftUI

/// Settings › Privacy: the crash and hang reports kept on this Mac, each with Share, and
/// Delete All. The same `diagnostics.share` and `diagnostics.clear` commands ⌘T runs.
struct CrashReportsSection: View {
    let model: BrowserModel
    @State private var confirmingDelete = false

    var body: some View {
        Section {
            if model.crashReports.isEmpty {
                Text("No crash or hang reports.").foregroundStyle(.secondary)
            }
            ForEach(model.crashReports) { report in
                CrashReportRow(model: model, report: report)
            }
            if !model.crashReports.isEmpty {
                Button("Delete All Crash Reports…", role: .destructive) { confirmingDelete = true }
            }
        } header: {
            Text("Crash Reports")
        } footer: {
            Text("Kept only on this Mac, without page addresses, titles or content. Share opens a new GitHub issue with the report filled in: read it, then submit it yourself if you want. Nothing is sent by itself.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .confirmationDialog("Delete every crash report on this Mac?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { model.perform(CommandInvocation(.diagnosticsClear)) }
        }
    }
}

/// One report: when, what kind and the summary, with its full text behind a disclosure.
private struct CrashReportRow: View {
    let model: BrowserModel
    let report: CrashReport

    var body: some View {
        DisclosureGroup {
            Text(report.text)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.kind == .crash ? String(localized: "Crash") : String(localized: "Hang"))
                    Text("\(report.date.formatted(date: .abbreviated, time: .shortened)) · \(report.summary)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("Share…") {
                    model.perform(CommandInvocation(.diagnosticsShare, ["report": .string(report.id.uuidString)]))
                }
                .help("Opens a new GitHub issue with this report, for you to read and submit")
            }
        }
    }
}
