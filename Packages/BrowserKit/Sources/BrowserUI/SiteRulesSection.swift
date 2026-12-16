import BrowserCore
import SwiftUI

/// Settings › Profiles: sites that always open in one profile.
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
                    Picker("Profile", selection: Binding(
                        get: { rule.profileID },
                        set: { model.setSiteRule(rule.site, profile: $0) }
                    )) {
                        ForEach(model.profiles.profiles) { profile in
                            Label(profile.name, systemImage: profile.symbol).tag(profile.id)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Button(role: .destructive) { model.setSiteRule(rule.site, profile: nil) } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove Rule")
                }
            }
            HStack {
                TextField("Site", text: $newSite, prompt: Text("example.com"))
                    .textFieldStyle(.plain)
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
            Text("Links, typed addresses and links from other apps open in that profile, subdomains too. Or use ⌘T “Always Open Site in Profile” on the site.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func add() {
        guard SiteProfileRules.normalize(newSite) != nil else { return }
        model.setSiteRule(newSite, profile: newProfile ?? model.activeProfile.id)
        newSite = ""
    }
}
