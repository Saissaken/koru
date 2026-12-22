import BrowserCore
import SwiftUI

/// Settings › Agents: connect AI apps over MCP, see who's allowed, stop or revoke them.
struct AgentSettingsSection: View {
    let model: BrowserModel

    var body: some View {
        Section {
            // Four buttons in a row overflow a narrow Settings window: then one Connect menu.
            ViewThatFits(in: .horizontal) {
                HStack { connectButtons }
                Menu("Connect an App") { connectButtons }.fixedSize()
            }
            ForEach(model.agents.access.clients) { client in
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(.secondary)
                    Text(client.name)
                    Spacer()
                    Button("Revoke…", role: .destructive) {
                        model.confirmThenPerform(CommandInvocation(.agentsRevoke, ["client": .string(client.id.uuidString)]))
                    }
                }
            }
            if model.agents.remoteAccess.isOn {
                RemoteAccessRow(model: model)
            }
            Picker("Agents work in", selection: Binding(
                get: { model.profiles.agentProfileID?.uuidString ?? AgentProfileChoice.active.argument },
                set: { model.perform(CommandInvocation(.agentsProfile, ["profile": .string($0)])) }
            )) {
                Text("The active profile").tag(AgentProfileChoice.active.argument)
                ForEach(model.profiles.profiles) { profile in
                    Label(profile.name, systemImage: profile.symbol).tag(profile.id.uuidString)
                }
                Divider()
                Text("New profile for agents").tag(AgentProfileChoice.new.argument)
            }
            if !model.agents.access.clients.isEmpty || model.agents.remoteAccess.isOn {
                Toggle("Pause agents", isOn: Binding(
                    get: { model.agents.activity.isPaused },
                    set: { $0 ? model.stopAgents() : model.resumeAgents() }
                ))
            }
        } footer: {
            Text("Connected apps work in their own tabs and never take yours. In the active profile they use your sign-ins; in a profile of their own they see none of your tabs or cookies.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var connectButtons: some View {
        ForEach(AgentClientKind.allCases, id: \.self) { kind in
            Button(String(localized: "Connect \(kind.displayName)")) {
                model.perform(CommandInvocation(.agentsConnect, ["client": .string(kind.rawValue)]))
            }
        }
    }
}

/// ChatGPT's connection while it's on: the address to give ChatGPT, and how to turn it off.
private struct RemoteAccessRow: View {
    let model: BrowserModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "network").foregroundStyle(.secondary)
                Text("ChatGPT")
                Spacer()
                if model.agents.remoteAccess.connectorURL != nil {
                    Button("Copy Address") { model.perform(CommandInvocation(.agentsRemoteStatus)) }
                } else {
                    Button("Copy Tunnel Command") {
                        model.perform(CommandInvocation(.agentsConnect, ["client": .string(AgentClientKind.chatGPT.rawValue)]))
                    }
                }
                Button("Disconnect…", role: .destructive) { model.confirmThenPerform(CommandInvocation(.agentsRemoteStop)) }
            }
            if let url = model.agents.remoteAccess.connectorURL {
                Text(url.absoluteString)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Text("Waiting for the tunnel. Paste the copied command in Terminal.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text("Anyone with this address can control Koru as an agent, in the agent profile, until you disconnect it.")
                .font(.footnote)
                .foregroundStyle(.orange)
            Text("The connection goes through Cloudflare's tunnel, so Cloudflare can see what ChatGPT reads and does in Koru, including page text.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let end = model.agents.remoteAccess.expiresAt {
                Text("Turns off at \(end.formatted(date: .omitted, time: .shortened)), or when you quit Koru.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
