import BrowserCore
import Foundation
import WebKit

/// Clear site data when Koru quits: `privacy.clearOnQuit`, `privacy.keepSite`, and the clearing
/// itself, which `BrowserApplication` runs before Koru quits. Which records stay is decided in
/// `SiteDataOnQuit` (BrowserCore).
extension BrowserModel {
    static let siteDataOnQuitCommands = [
        CommandRunner([.privacyClearOnQuit, .privacyKeepSite]) { model, invocation, _ in try model.runSiteDataOnQuitCommand(invocation) },
    ]

    private func runSiteDataOnQuitCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .privacyClearOnQuit:
            settings.clearsSiteDataOnQuit = invocation.boolean("enabled") ?? !settings.clearsSiteDataOnQuit
            guard settings.clearsSiteDataOnQuit else { return CommandResult(String(localized: "Website data stays when Koru quits.")) }
            let kept = settings.sitesKeptOnQuit
            if kept.isEmpty { return CommandResult(String(localized: "Koru clears cookies and website data when it quits.")) }
            let sites = kept.joined(separator: ", ")
            return CommandResult(String(localized: "Koru clears cookies and website data when it quits, except \(sites)."))
        case .privacyKeepSite:
            let typed = invocation.string("site") ?? (tabs.selected?.url?.host).map { SiteAddress.site(of: $0) }
            guard let typed, !typed.isEmpty else { throw CommandError.unavailable("No website is open.") }
            let keep = invocation.boolean("keep") ?? !settings.keepsSiteOnQuit(typed)
            guard let site = settings.keepSiteOnQuit(typed, keep: keep) else { throw CommandError.invalidValue("site", typed) }
            return CommandResult(keep ? String(localized: "\(site) keeps its data when Koru quits.") : String(localized: "\(site) is cleared when Koru quits."))
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    /// Removes the cookies and website data of every profile and container, except kept sites.
    /// Profiles not open in this run are cleared too, through their stores on disk.
    func clearSiteDataOnQuit() async {
        let kept = settings.sitesKeptOnQuit
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        for store in dataStoresToClearOnQuit() {
            let records = await store.dataRecords(ofTypes: types)
            let gone = records.filter { !SiteDataOnQuit.keeps(record: $0.displayName, sites: kept) }
            if !gone.isEmpty { await store.removeData(ofTypes: types, for: gone) }
        }
    }

    private func dataStoresToClearOnQuit() -> [WKWebsiteDataStore] {
        profiles.profiles.flatMap { profile -> [WKWebsiteDataStore] in
            if let open = profileStore.sessions[profile.id] { return open.allDataStores }
            let containers = ProfileSession.containersStore(in: profileStore.folder(of: profile.id)).load(with: .shared)?.containers ?? []
            return ([profile.id] + containers.map(\.id)).map { WKWebsiteDataStore(forIdentifier: $0) }
        }
    }
}
