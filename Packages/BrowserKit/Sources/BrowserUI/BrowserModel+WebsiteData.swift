import BrowserCore
import Foundation
import WebKit

/// Clearing what sites stored: cookies, local storage, IndexedDB, service workers, cache.
/// Only the active profile's WebKit stores, its containers' included; other profiles keep their sign-ins.
extension BrowserModel {
    /// Removes every site's data, or one site's and its subdomains'. Open pages reload so they
    /// don't keep using what was in memory.
    func clearWebsiteData(site text: String?) async throws -> CommandResult {
        let stores = session.allDataStores
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        if let text, !text.isEmpty {
            guard let site = SharedSignIns.normalize(text) else { throw CommandError.invalidValue("site", text) }
            var domains: [String] = []
            for store in stores {
                let records = await store.dataRecords(ofTypes: types)
                // WebKit keeps data by registrable domain ("google.com"), so a subdomain clears its whole domain.
                let matching = records.filter {
                    SharedSignIns.cookieDomain($0.displayName, isCoveredBy: site) || SharedSignIns.cookieDomain(site, isCoveredBy: $0.displayName)
                }
                await store.removeData(ofTypes: types, for: matching)
                domains += matching.map(\.displayName)
            }
            session.reloadPages { host in domains.contains { SharedSignIns.cookieDomain(host, isCoveredBy: $0) } }
            return CommandResult(String(localized: "Cleared cookies and website data for \(site)."))
        }
        for store in stores { await store.removeData(ofTypes: types, modifiedSince: .distantPast) }
        session.reloadPages { _ in true }
        return CommandResult(String(localized: "Cleared cookies and website data for every site in this profile."))
    }
}
