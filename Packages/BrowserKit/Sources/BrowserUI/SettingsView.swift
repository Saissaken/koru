import BrowserCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: BrowserModel

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Sidebar", selection: $model.settings.sidebarPosition) {
                    Text("Left").tag(SidebarPosition.leading)
                    Text("Right").tag(SidebarPosition.trailing)
                }
                .pickerStyle(.segmented)
                Toggle("Show sidebar", isOn: $model.settings.isSidebarVisible)
                Text("Toggle it any time with ⌘S.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                ForEach(model.profiles.profiles) { profile in
                    ProfileSettingsRow(model: model, profile: profile)
                }
                Button("New Profile") { model.addProfile() }
            } header: {
                Text("Profiles")
            } footer: {
                Text("Each profile has its own sign-ins, cookies and tabs. Switch with ⌃1, ⌃2…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker("Put unused tabs to sleep", selection: $model.settings.hibernateAfterMinutes) {
                    ForEach(Hibernation.choices, id: \.self) { minutes in
                        Text(minutes == 0 ? String(localized: "Never") : String(localized: "After \(minutes) minutes")).tag(minutes)
                    }
                }
            } header: {
                Text("Performance")
            } footer: {
                Text("A sleeping tab frees its memory and reloads when you open it. Tabs playing sound or using the camera stay awake.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            AgentSettingsSection(model: model)
            if !model.features.isEmpty {
                Section {
                    ForEach(model.features, id: \.id) { feature in
                        Toggle(isOn: Binding(get: { model.isEnabled(feature) }, set: { model.setEnabled(feature, $0) })) {
                            Text(feature.displayName)
                            Text(feature.summary)
                        }
                    }
                } header: {
                    Text("Features")
                } footer: {
                    Text("Changes apply to pages you load next.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Search") {
                Picker("Search engine", selection: $model.settings.searchEngine) {
                    ForEach(SearchEngine.builtIn) { engine in
                        Text(engine.name).tag(engine)
                    }
                }
            }
            Section("Updates") {
                Picker("Channel", selection: $model.settings.updateChannel) {
                    Text("Stable").tag(UpdateChannel.stable)
                    Text("Nightly").tag(UpdateChannel.nightly)
                }
                Text("Nightly builds come from every change. Stable ones are tested releases.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ProfileSettingsRow: View {
    let model: BrowserModel
    let profile: Profile
    @State private var name = ""
    @State private var confirmingDelete = false

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Profile.symbols, id: \.self) { symbol in
                    Button { model.updateProfile(profile.id) { $0.symbol = symbol } } label: { Image(systemName: symbol) }
                }
            } label: {
                Image(systemName: profile.symbol)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            TextField("Name", text: $name)
                .textFieldStyle(.plain)
                .onSubmit { commitName() }
            Button(role: .destructive) { confirmingDelete = true } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .disabled(model.profiles.profiles.count < 2)
            .help("Delete Profile")
        }
        .onAppear { name = profile.name }
        .onDisappear { commitName() }
        .confirmationDialog("Delete \(profile.name)?", isPresented: $confirmingDelete) {
            Button("Delete Profile", role: .destructive) {
                Task { await model.deleteProfile(profile.id) }
            }
        } message: {
            Text("Its tabs, sign-ins, cookies and website data are removed from this Mac.")
        }
    }

    private func commitName() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed != profile.name { model.updateProfile(profile.id) { $0.name = trimmed } }
    }
}

@MainActor
final class SettingsWindowController: NSWindowController {
    init(model: BrowserModel) {
        let controller = NSHostingController(rootView: SettingsView(model: model))
        controller.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "Settings")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// Settings › Agents: connect AI apps over MCP, see who's allowed, stop or revoke them.
private struct AgentSettingsSection: View {
    let model: BrowserModel

    var body: some View {
        Section {
            HStack {
                ForEach(AgentClientKind.allCases, id: \.self) { kind in
                    Button(String(localized: "Connect \(kind.displayName)")) {
                        model.perform(CommandInvocation(.agentsConnect, ["client": .string(kind.rawValue)]))
                    }
                }
            }
            ForEach(model.agentAccess.clients) { client in
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(.secondary)
                    Text(client.name)
                    Spacer()
                    Button("Revoke", role: .destructive) { model.revokeAgent(client.id) }
                }
            }
            if !model.agentAccess.clients.isEmpty {
                Toggle("Pause agents", isOn: Binding(
                    get: { model.agent.isPaused },
                    set: { $0 ? model.stopAgents() : model.resumeAgents() }
                ))
            }
        } header: {
            Text("Agents")
        } footer: {
            Text("Connected apps use Koru over MCP, in your active profile and with your sign-ins. They work in their own tabs without taking yours. Only this Mac can connect.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
