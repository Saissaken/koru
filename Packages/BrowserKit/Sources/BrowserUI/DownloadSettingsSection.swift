import BrowserCore
import SwiftUI

/// Settings › General: where downloads go, and whether each one asks. Both buttons run `settings.*` commands.
struct DownloadSettingsSection: View {
    let model: BrowserModel

    var body: some View {
        Section {
            LabeledContent("Download folder") {
                HStack {
                    Text(folderName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(Text(verbatim: model.settings.downloadLocation?.path ?? String(localized: "Downloads")))
                    Button("Choose…") { model.perform(CommandInvocation(.settingsDownloadFolder)) }
                }
            }
            Toggle("Ask where to save each file", isOn: Binding(
                get: { model.settings.asksWhereToSave },
                set: { model.perform(CommandInvocation(.settingsAskWhereToSave, ["enabled": .boolean($0)])) }
            ))
        } footer: {
            Footer("Downloads go to this folder, or to the place you pick each time.")
        }
    }

    private var folderName: String {
        model.settings.downloadLocation?.name ?? String(localized: "Downloads")
    }
}
