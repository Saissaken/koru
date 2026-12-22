import BrowserCore
import SwiftUI

/// Settings › Websites: clear history, and cookies and website data, for the active profile.
/// The same `history.clear` and `privacy.clearWebsiteData` commands ⌘T runs; clearing everything asks first.
struct WebsiteDataSection: View {
    let model: BrowserModel

    var body: some View {
        Section {
            if let site = model.currentPermissionSite {
                Button("Clear Data for \(site)") {
                    model.perform(CommandInvocation(.privacyClearWebsiteData, ["site": .string(site)]))
                }
            }
            Button("Clear Cookies and Website Data…", role: .destructive) {
                model.confirmThenPerform(CommandInvocation(.privacyClearWebsiteData))
            }
            Button("Clear History…") { model.confirmThenPerform(CommandInvocation(.historyClear)) }
        } header: {
            Text("Website Data")
        } footer: {
            Text("Only this profile. Clearing cookies signs you out of the sites.").font(.footnote).foregroundStyle(.secondary)
        }
        ClearOnQuitSection(model: model)
    }
}

/// Clearing every profile's website data when Koru quits, and the sites that keep theirs.
/// The same `privacy.clearOnQuit` and `privacy.keepSite` commands ⌘T runs.
private struct ClearOnQuitSection: View {
    let model: BrowserModel

    var body: some View {
        Section {
            Toggle("Clear cookies and website data when Koru quits", isOn: Binding(
                get: { model.settings.clearsSiteDataOnQuit },
                set: { model.perform(CommandInvocation(.privacyClearOnQuit, ["enabled": .boolean($0)])) }
            ))
            if model.settings.clearsSiteDataOnQuit {
                if let site = model.currentPermissionSite, !model.settings.keepsSiteOnQuit(site) {
                    Button("Keep Data for \(site)") {
                        model.perform(CommandInvocation(.privacyKeepSite, ["site": .string(site), "keep": .boolean(true)]))
                    }
                }
                ForEach(model.settings.sitesKeptOnQuit, id: \.self) { site in
                    HStack {
                        Text(site)
                        Spacer()
                        Button("Stop Keeping") {
                            model.perform(CommandInvocation(.privacyKeepSite, ["site": .string(site), "keep": .boolean(false)]))
                        }
                    }
                }
            }
        } footer: {
            Text("Every profile and container. Kept sites stay signed in.").font(.footnote).foregroundStyle(.secondary)
        }
    }
}
