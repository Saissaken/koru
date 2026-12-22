import BrowserCore
import SwiftUI

/// Settings › Websites: every watched page, with what it waits for and when it was last checked.
/// The minus button and Check Now run the same `watch.remove` and `watch.check` commands ⌘T runs.
struct WatchedPagesSection: View {
    let model: BrowserModel

    var body: some View {
        let watches = model.pageWatcher.list.watches
        Section {
            if watches.isEmpty {
                Text("No page is being watched.").foregroundStyle(.secondary)
            }
            ForEach(watches) { watch in
                WatchedPageRow(model: model, watch: watch)
            }
            if !model.pageWatcher.list.active.isEmpty {
                HStack {
                    Spacer()
                    Button("Check Now") { model.perform(CommandInvocation(.watchCheck)) }
                }
            }
        } header: {
            Text("Watched pages")
        } footer: {
            Text("Koru checks these pages and sends a notification when what you asked for happens. Add one with ⌘T \"Watch This Page for Changes\". Pages are checked only while Koru is open; any that came due while it was closed are checked soon after it opens.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

/// One watched page: its title, its condition, and its state.
private struct WatchedPageRow: View {
    let model: BrowserModel
    let watch: PageWatch

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(watch.title)
                    .lineLimit(1)
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .help(Text(verbatim: watch.url.absoluteString))
            Spacer()
            RemoveRowButton(title: String(localized: "Stop Watching \(watch.title)")) {
                model.perform(CommandInvocation(.watchRemove, ["id": .string(watch.id.uuidString)]))
            }
        }
    }

    private var details: String {
        var parts = [watch.url.host ?? watch.url.absoluteString]
        parts.append(watch.condition ?? String(localized: "Any change"))
        if watch.isFinished {
            parts.append(String(localized: "Done"))
        } else if let checked = watch.lastCheckedAt {
            parts.append(String(localized: "Checked \(checked.formatted(.relative(presentation: .named)))"))
        } else {
            parts.append(String(localized: "Not checked yet"))
        }
        if watch.addedByAgent == true { parts.append(String(localized: "Added by an agent")) }
        return parts.joined(separator: " · ")
    }
}
