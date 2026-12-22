import AppKit
import BrowserCore
import SwiftUI

/// One site's permissions, each with Ask, Allow and Block (Default, Allow and Block for pop-ups
/// and autoplay, which never ask; Allow and Block for JavaScript, allowed by default). Used by
/// Settings › Websites and by the site's info popover. Every change runs `permissions.set`, like the command bar.
struct SitePermissionsList: View {
    let model: BrowserModel
    let host: String

    var body: some View {
        ForEach(SitePermission.allCases) { permission in
            Picker(selection: Binding(
                get: {
                    let decision = model.session.permissions.decision(permission, for: host)
                    return decision == .ask && permission.isAllowedByDefault ? .allow : decision
                },
                set: { decision in
                    model.perform(CommandInvocation(.permissionsSet, [
                        "permission": .string(permission.rawValue),
                        "decision": .string(decision.rawValue),
                        "site": .string(host),
                    ]))
                }
            )) {
                if permission.asks {
                    Text("Ask").tag(PermissionDecision.ask)
                } else if !permission.isAllowedByDefault {
                    Text("Default").tag(PermissionDecision.ask)
                }
                Text("Allow").tag(PermissionDecision.allow)
                Text("Block").tag(PermissionDecision.deny)
            } label: {
                Label(permission.displayName, systemImage: permission.symbol)
            }
        }
    }
}

/// Settings › Websites: the current site first, then every site with a remembered choice.
struct WebsitesSettingsSection: View {
    let model: BrowserModel
    @State private var systemAllowsNotifications: Bool?

    var body: some View {
        Group { sections }
            .task { systemAllowsNotifications = await WebNotificationCenter.shared.systemAllows() }
    }

    @ViewBuilder private var sections: some View {
        if let site = model.currentPermissionSite {
            Section {
                SitePermissionsList(model: model, host: site)
            } header: {
                Text("Current website: \(site)")
            }
        }
        let sites = model.session.permissions.siteNames.filter { $0 != model.currentPermissionSite }
        Section {
            if sites.isEmpty {
                Text("No other website has asked yet.").foregroundStyle(.secondary)
            }
            ForEach(sites, id: \.self) { site in
                DisclosureGroup {
                    SitePermissionsList(model: model, host: site)
                    HStack {
                        Spacer()
                        Button("Reset \(site)") {
                            model.perform(CommandInvocation(.permissionsReset, ["site": .string(site)]))
                        }
                    }
                } label: {
                    HStack {
                        Text(site)
                        Spacer()
                        ForEach(model.session.permissions.rules(for: site), id: \.permission) { rule in
                            Image(systemName: rule.permission.symbol)
                                .foregroundStyle(rule.decision == .allow ? Color.accentColor : Color.secondary)
                                .help(rule.decision == .allow ? rule.permission.displayName : String(localized: "\(rule.permission.displayName) blocked"))
                        }
                    }
                }
            }
        } header: {
            Text("Other websites")
        } footer: {
            Text("Choices belong to the active profile. A site in a background tab, like an agent's, is never asked: it's refused unless you allowed it here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        if systemAllowsNotifications == false {
            Section {
                HStack {
                    Text("macOS doesn't let Koru show notifications.")
                    Spacer()
                    Button("Open System Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        }
    }
}
