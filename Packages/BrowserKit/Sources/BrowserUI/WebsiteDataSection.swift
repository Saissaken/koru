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
    }
}
