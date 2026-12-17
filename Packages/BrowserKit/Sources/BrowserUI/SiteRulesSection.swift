import BrowserCore
import SwiftUI

/// Settings › Profiles: sites that always open in one profile. Changes run `sites.setProfile`
/// and `sites.clearProfile`, like the command bar.
struct SiteRulesSection: View {
    let model: BrowserModel
    @State private var newSite = ""
    @State private var newProfile: Profile.ID?

    var body: some View {
        Section {
            ForEach(model.siteRules.rules) { rule in
                HStack {
                    Text(rule.site)
                    Spacer()
                    Picker(String(localized: "Profile for \(rule.site)"), selection: Binding(
                        get: { rule.profileID },
                        set: { setRule(rule.site, profile: $0) }
                    )) {
                        ForEach(model.profiles.profiles) { profile in
                            Label(profile.name, systemImage: profile.symbol).tag(profile.id)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    RemoveRowButton(title: String(localized: "Remove \(rule.site)")) {
                        model.perform(CommandInvocation(.sitesClearProfile, ["site": .string(rule.site)]))
                    }
                }
            }
            HStack {
                TextField("Site", text: $newSite, prompt: Text("example.com"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .onSubmit(add)
                Picker("Profile", selection: Binding(
                    get: { newProfile ?? model.activeProfile.id },
                    set: { newProfile = $0 }
                )) {
                    ForEach(model.profiles.profiles) { profile in
                        Label(profile.name, systemImage: profile.symbol).tag(profile.id)
                    }
                }
                .labelsHidden()
                .fixedSize()
                Button("Add", action: add)
                    .disabled(SiteProfileRules.normalize(newSite) == nil)
            }
        } header: {
            Text("Sites that always open in a profile")
        } footer: {
            Text("Links, typed addresses and links from other apps open in that profile, subdomains too. Or use “Always Open Site in Profile” in \(model.commandBarKeys) on the site.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func add() {
        guard SiteProfileRules.normalize(newSite) != nil else { return }
        setRule(newSite, profile: newProfile ?? model.activeProfile.id)
        newSite = ""
    }

    private func setRule(_ site: String, profile: Profile.ID) {
        model.perform(CommandInvocation(.sitesSetProfile, ["site": .string(site), "profile": .string(profile.uuidString)]))
    }
}
