import BrowserCore
import SwiftUI

/// Settings › Websites: clear history, and cookies and website data, for the active profile.
/// The same `history.clear` and `privacy.clearWebsiteData` commands ⌘T runs.
struct WebsiteDataSection: View {
    let model: BrowserModel
    @State private var confirmingAll = false

    var body: some View {
        Section {
            if let site = model.currentPermissionSite {
                Button("Clear Data for \(site)") {
                    model.perform(CommandInvocation(.privacyClearWebsiteData, ["site": .string(site)]))
                }
            }
            Button("Clear Cookies and Website Data…", role: .destructive) { confirmingAll = true }
            Button("Clear History") { model.perform(CommandInvocation(.historyClear)) }
        } header: {
            Text("Website Data")
        } footer: {
            Text("Only this profile. Clearing cookies signs you out of the sites.").font(.footnote).foregroundStyle(.secondary)
        }
        .confirmationDialog("Clear cookies and website data for every site in this profile?", isPresented: $confirmingAll) {
            Button("Clear", role: .destructive) { model.perform(CommandInvocation(.privacyClearWebsiteData)) }
        } message: {
            Text("You'll be signed out of sites in this profile. Other profiles keep theirs.")
        }
    }
}
