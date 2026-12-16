import BrowserCore
import SwiftUI
import WebEngine

/// Settings › General: which browser Koru tells sites it is, overall and per site.
struct BrowserIdentitySection: View {
    @Bindable var model: BrowserModel

    var body: some View {
        Section {
            Picker("Present as", selection: $model.settings.userAgents.defaultIdentity) {
                ForEach(BrowserIdentity.allCases) { identity in
                    Text(name(identity)).tag(identity)
                }
            }
            ForEach(model.settings.userAgents.sites.keys.sorted(), id: \.self) { site in
                HStack {
                    Text(site)
                    Spacer()
                    Picker("", selection: siteBinding(site)) {
                        ForEach(BrowserIdentity.allCases) { identity in
                            Text(name(identity)).tag(identity)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Button {
                        model.settings.userAgents.set(nil, for: site)
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(Text("Use the default on \(site)"))
                }
            }
        } header: {
            Text("Browser identity")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Koru uses Safari's engine, so it presents as Safari \(WebEngine.safariVersion), the version on this Mac. If a site says your browser isn't supported, ⌘T “Present as Chrome on This Site”. Streaming sites like Netflix need Safari.")
                Text(UserAgent.string(for: model.settings.userAgents.defaultIdentity, safariVersion: WebEngine.safariVersion))
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private func name(_ identity: BrowserIdentity) -> String {
        switch identity {
        case .safari: String(localized: "Safari \(WebEngine.safariVersion)")
        case .chrome: String(localized: "Chrome \(UserAgent.chromeMajor(on: Date()))")
        case .firefox: String(localized: "Firefox \(UserAgent.firefoxMajor(on: Date()))")
        case .edge: String(localized: "Edge \(UserAgent.chromeMajor(on: Date()))")
        }
    }

    private func siteBinding(_ site: String) -> Binding<BrowserIdentity> {
        Binding(
            get: { model.settings.userAgents.sites[site] ?? model.settings.userAgents.defaultIdentity },
            set: { model.settings.userAgents.set($0, for: site) }
        )
    }
}
