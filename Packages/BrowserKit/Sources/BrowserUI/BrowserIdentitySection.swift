import BrowserCore
import SwiftUI
import WebEngine

/// Settings › General: which browser Koru tells sites it is, overall and per site.
/// Changes run `userAgent.set` and `userAgent.setForSite`, like the command bar.
struct BrowserIdentitySection: View {
    let model: BrowserModel

    var body: some View {
        Section {
            Picker("Present as", selection: Binding(
                get: { model.settings.userAgents.defaultIdentity },
                set: { model.perform(CommandInvocation(.userAgentSet, ["identity": .string($0.rawValue)])) }
            )) {
                ForEach(BrowserIdentity.allCases) { identity in
                    Text(name(identity)).tag(identity)
                }
            }
            ForEach(model.settings.userAgents.sites.keys.sorted(), id: \.self) { site in
                HStack {
                    Text(site)
                    Spacer()
                    Picker(String(localized: "Browser identity for \(site)"), selection: siteBinding(site)) {
                        ForEach(BrowserIdentity.allCases) { identity in
                            Text(name(identity)).tag(identity)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    RemoveRowButton(title: String(localized: "Use the Default on \(site)")) { setIdentity("default", for: site) }
                }
            }
        } header: {
            Text("Browser identity")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Koru uses Safari's engine, so it presents as Safari \(WebEngine.safariVersion), the version on this Mac. If a site says your browser isn't supported, use “Present as Chrome on This Site” in \(model.commandBarKeys). Streaming sites like Netflix need Safari.")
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
            set: { setIdentity($0.rawValue, for: site) }
        )
    }

    private func setIdentity(_ identity: String, for site: String) {
        model.perform(CommandInvocation(.userAgentSetForSite, ["identity": .string(identity), "site": .string(site)]))
    }
}
