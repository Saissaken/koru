import AppKit
import BrowserCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Profiles: apps whose links always open in one profile. Changes run
/// `sites.setProfileForApp` and `sites.clearProfileForApp`, like the command bar.
struct AppRulesSection: View {
    let model: BrowserModel
    @State private var newProfile: Profile.ID?

    var body: some View {
        Section {
            ForEach(model.siteRules.apps) { rule in
                HStack {
                    Text(rule.name)
                    Spacer()
                    Picker(String(localized: "Profile for links from \(rule.name)"), selection: Binding(
                        get: { rule.profileID },
                        set: { setRule(rule.bundleID, profile: $0) }
                    )) {
                        profileOptions
                    }
                    .labelsHidden()
                    .fixedSize()
                    RemoveRowButton(title: String(localized: "Remove \(rule.name)")) {
                        model.perform(CommandInvocation(.sitesClearProfileForApp, ["app": .string(rule.bundleID)]))
                    }
                }
            }
            HStack {
                Spacer()
                Picker("Profile", selection: Binding(
                    get: { newProfile ?? model.activeProfile.id },
                    set: { newProfile = $0 }
                )) {
                    profileOptions
                }
                .labelsHidden()
                .fixedSize()
                Button("Add App…", action: chooseApp)
            }
        } header: {
            Text("Apps whose links open in a profile")
        } footer: {
            Text("Links you open from that app, like Slack or Mail, open in that profile. A site's own rule wins. Or use “Always Open Links from App in Profile” in \(model.commandBarKeys) after opening a link from it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var profileOptions: some View {
        ForEach(model.profiles.profiles) { profile in
            Label(profile.name, systemImage: profile.symbol).tag(profile.id)
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.prompt = String(localized: "Choose")
        guard panel.runModal() == .OK, let url = panel.url, let app = LinkSource(appAt: url) else { return }
        setRule(app.bundleID, profile: newProfile ?? model.activeProfile.id)
    }

    private func setRule(_ app: String, profile: Profile.ID) {
        model.perform(CommandInvocation(.sitesSetProfileForApp, ["app": .string(app), "profile": .string(profile.uuidString)]))
    }
}
