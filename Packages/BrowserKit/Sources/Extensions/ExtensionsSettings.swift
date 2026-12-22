import AppKit
import BrowserCore
import SwiftUI

/// Settings › Extensions: what's installed, each one on or off, and ways to add more.
/// Every button runs one of the feature's commands, so ⌘T, agents and the CLI can do the same.
struct ExtensionsSettings: View {
    let feature: ExtensionsFeature
    @Bindable var state: ExtensionsState
    @State private var webStoreText = ""

    var body: some View {
        Section {
            if state.installed.extensions.isEmpty {
                Text("No extensions yet.").foregroundStyle(.secondary)
            }
            ForEach(state.installed.extensions) { installed in
                ExtensionRow(feature: feature, state: state, installed: installed)
            }
        } footer: {
            note("Extensions run in every profile, each with its own data. Use one from ⌘T by typing its name.")
        }

        Section {
            HStack {
                TextField("Chrome Web Store link or id", text: $webStoreText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(installFromStore)
                Button("Install", action: installFromStore)
                    .disabled(webStoreText.trimmingCharacters(in: .whitespaces).isEmpty || state.busy)
            }
            HStack {
                if state.busy { ProgressView().controlSize(.small) }
                if let message = state.message {
                    Text(message).foregroundStyle(.red).font(.footnote)
                }
                Spacer()
                Button("Open Chrome Web Store") { feature.openWebStore() }
                Button("Install from File…") { feature.perform(CommandInvocation(.extensionsInstall)) }
                    .disabled(state.busy)
            }
            Toggle("Developer mode: install unsigned folders and .zip files", isOn: Binding(
                get: { state.preferences.developerMode },
                set: { on in feature.perform(CommandInvocation(.extensionsDeveloperMode, ["on": .boolean(on)])) }
            ))
        } header: {
            Text("Add an Extension")
        } footer: {
            note("On a Chrome Web Store page, ⌘T › Install Extension adds the extension you're looking at. A file can be a .crx, or a folder or .zip in developer mode.")
        }
    }

    private func installFromStore() {
        let text = webStoreText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        webStoreText = ""
        feature.perform(CommandInvocation(.extensionsInstall, ["source": .string(text)]))
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }
}

private struct ExtensionRow: View {
    let feature: ExtensionsFeature
    let state: ExtensionsState
    let installed: InstalledExtension
    @State private var editingSites = false
    @State private var sitesText = ""

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(installed.name).fontWeight(.medium)
                    Text(installed.version).foregroundStyle(.secondary).font(.caption)
                }
                if !installed.summary.isEmpty {
                    Text(installed.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(installed.accessSummary).font(.caption).foregroundStyle(.secondary)
                let shortcuts = (state.commands[installed.id] ?? []).compactMap { command in command.shortcut.map { "\($0) \(command.title)" } }
                if !shortcuts.isEmpty {
                    Text("Shortcuts: \(shortcuts.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
                }
                siteAccess
                if let error = state.loadErrors[installed.id] {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                HStack(spacing: 12) {
                    if state.withOptions.contains(installed.id) {
                        Button("Settings") { run(.extensionsOptions) }
                    }
                    Button("Remove", role: .destructive) { run(.extensionsRemove) }
                }
                .buttonStyle(.link)
                .font(.caption)
                .padding(.top, 2)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { installed.isEnabled },
                set: { on in feature.perform(CommandInvocation(.extensionsToggle, ["extension": .string(installed.id), "enabled": .boolean(on)])) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
        }
        .padding(.vertical, 2)
    }

    /// Every site it asks for, only a site you use it on, or only the sites you list. Each runs `extensions.siteAccess`.
    @ViewBuilder private var siteAccess: some View {
        let access = state.preferences.siteAccess(of: installed.id)
        Picker("Site access", selection: Binding(
            get: { editingSites ? "sites" : Self.tag(of: access) },
            set: { tag in
                if tag == "sites" {
                    if case .sites(let hosts) = access { sitesText = hosts.joined(separator: ", ") }
                    editingSites = true
                } else {
                    editingSites = false
                    setAccess(tag)
                }
            }
        )) {
            Text("On all sites it asks for").tag("all")
            Text("On click").tag("click")
            Text("On specific sites").tag("sites")
        }
        .pickerStyle(.menu)
        .font(.caption)
        .fixedSize()
        if editingSites {
            HStack {
                TextField("example.com, news.site", text: $sitesText)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .onSubmit(saveSites)
                Button("Save", action: saveSites)
                    .disabled(sitesText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } else if Self.tag(of: access) == "sites" {
            Text(access.summary).font(.caption).foregroundStyle(.secondary)
        }
    }

    private static func tag(of access: ExtensionSiteAccess) -> String {
        switch access {
        case .allSites: "all"
        case .onClick: "click"
        case .sites: "sites"
        }
    }

    private func setAccess(_ tag: String, sites: String? = nil) {
        var arguments: [String: CommandValue] = ["extension": .string(installed.id), "access": .string(tag)]
        if let sites { arguments["sites"] = .string(sites) }
        feature.perform(CommandInvocation(.extensionsSiteAccess, arguments))
    }

    private func saveSites() {
        guard !sitesText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        setAccess("sites", sites: sitesText)
        editingSites = false
    }

    @ViewBuilder private var icon: some View {
        if let image = state.icons[installed.id] {
            Image(nsImage: image).resizable().frame(width: 28, height: 28)
        } else {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
        }
    }

    private func run(_ id: CommandID) {
        feature.perform(CommandInvocation(id, ["extension": .string(installed.id)]))
    }
}
