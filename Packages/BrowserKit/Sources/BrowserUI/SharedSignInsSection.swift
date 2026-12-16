import BrowserCore
import SwiftUI

/// Settings › Agents: sites whose sign-ins agents may use in their own profile.
struct SharedSignInsSection: View {
    let model: BrowserModel
    @State private var newSite = ""
    @State private var newProfile: Profile.ID?

    /// Profiles a sign-in can come from: every one but the agents' own.
    private var sourceProfiles: [Profile] {
        model.profiles.profiles.filter { $0.id != model.profiles.agentProfileID }
    }

    var body: some View {
        if model.profiles.agentProfileID != nil {
            Section {
                ForEach(model.sharedSignIns.sites) { entry in
                    HStack {
                        Text(entry.site)
                        Spacer()
                        Text(model.profiles.profile(entry.profileID)?.name ?? String(localized: "Deleted profile"))
                            .foregroundStyle(.secondary)
                        Button(role: .destructive) {
                            model.perform(CommandInvocation(.agentsUnshareSignIn, ["site": .string(entry.site)]))
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Stop Sharing")
                    }
                }
                HStack {
                    TextField("Site", text: $newSite, prompt: Text("github.com"))
                        .textFieldStyle(.plain)
                        .onSubmit(add)
                    Picker("From", selection: Binding(
                        get: { selectedSource },
                        set: { newProfile = $0 }
                    )) {
                        ForEach(sourceProfiles) { profile in
                            Label(profile.name, systemImage: profile.symbol).tag(Optional(profile.id))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Button("Share", action: add)
                        .disabled(SharedSignIns.normalize(newSite) == nil || selectedSource == nil)
                }
                if !model.sharedSignIns.isEmpty {
                    HStack {
                        Spacer()
                        Button("Sync Now") { model.perform(CommandInvocation(.agentsSyncSignIns)) }
                    }
                }
            } header: {
                Text("Sign-ins agents can use")
            } footer: {
                Text("Nothing is shared until you add a site. Its cookies, subdomains too, are copied into the agents' profile when they start working; removing a site deletes them there. Site data like local storage isn't copied.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The profile to copy from: the one picked, else the active one, else the first that isn't the agents'.
    private var selectedSource: Profile.ID? {
        let ids = sourceProfiles.map(\.id)
        if let newProfile, ids.contains(newProfile) { return newProfile }
        if ids.contains(model.profiles.activeID) { return model.profiles.activeID }
        return ids.first
    }

    private func add() {
        guard SharedSignIns.normalize(newSite) != nil, let source = selectedSource else { return }
        model.perform(CommandInvocation(.agentsShareSignIn, ["site": .string(newSite), "profile": .string(source.uuidString)]))
        newSite = ""
    }
}
