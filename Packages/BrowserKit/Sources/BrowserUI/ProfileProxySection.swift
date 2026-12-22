import BrowserCore
import SwiftUI

/// Settings › Profiles: the proxy each profile goes through. Saving runs `profiles.setProxy`,
/// removing runs `profiles.clearProxy`, like ⌘T.
struct ProfileProxySection: View {
    let model: BrowserModel
    @State private var editing: Profile?

    var body: some View {
        Section {
            ForEach(model.profiles.profiles) { profile in
                LabeledContent {
                    HStack {
                        Text(profile.proxy?.summary ?? String(localized: "None"))
                            .foregroundStyle(.secondary)
                        Button("Edit…") { editing = profile }
                        if profile.proxy != nil {
                            Button("Remove") {
                                model.perform(CommandInvocation(.profilesClearProxy, ["profile": .string(profile.id.uuidString)]))
                            }
                        }
                    }
                } label: {
                    Label(profile.name, systemImage: profile.symbol)
                }
            }
        } header: {
            Text("Proxy")
        } footer: {
            Text("Each profile's pages and containers can go through an HTTP or SOCKS5 proxy, for example work through the office. HTTP/3 connections still go straight to the site, so a proxy doesn't hide your address; use a VPN for that. DNS goes through macOS. A change reaches pages already open after Koru restarts.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .sheet(item: $editing) { profile in
            ProxyEditor(model: model, profile: profile) { editing = nil }
        }
    }
}

/// The proxy of one profile: type, host, port, and a user name and password when it asks for one.
private struct ProxyEditor: View {
    let model: BrowserModel
    let profile: Profile
    let done: () -> Void
    @State private var kind = ProfileProxy.Kind.http
    @State private var host = ""
    @State private var port = ""
    @State private var username = ""
    @State private var password = ""
    @State private var problem: String?

    var body: some View {
        Form {
            Picker("Type", selection: $kind) {
                Text("HTTP").tag(ProfileProxy.Kind.http)
                Text("SOCKS5").tag(ProfileProxy.Kind.socks5)
            }
            TextField("Host", text: $host, prompt: Text(verbatim: "proxy.example.com"))
            TextField("Port", text: $port, prompt: Text(verbatim: "8080"))
            TextField("User name", text: $username, prompt: Text("Optional"))
            SecureField("Password", text: $password, prompt: Text("Kept in the Keychain"))
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: done)
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .navigationTitle(Text("Proxy for \(profile.name)"))
        .onAppear(perform: load)
    }

    private func load() {
        guard let proxy = profile.proxy else { return }
        kind = proxy.kind
        host = proxy.host
        port = String(proxy.port)
        username = proxy.username ?? ""
    }

    /// An empty password keeps the saved one, so the field never has to show it.
    private func save() {
        var arguments: [String: CommandValue] = [
            "profile": .string(profile.id.uuidString), "type": .string(kind.rawValue),
            "host": .string(host), "port": .integer(Int(port.trimmingCharacters(in: .whitespaces)) ?? 0),
            "username": .string(username),
        ]
        if !password.isEmpty { arguments["password"] = .string(password) }
        Task {
            do {
                try await model.run(CommandInvocation(.profilesSetProxy, arguments))
                done()
            } catch {
                problem = (error as? CommandError)?.description ?? error.localizedDescription
            }
        }
    }
}
