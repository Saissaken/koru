import AppKit
import BrowserCore
import SecurityInterface
import WebEngine
import WebKit

/// The lock: whether a site's connection is secure, its certificate, and its cookies in this profile.
extension BrowserModel {
    /// `site.info`, `site.certificate`, `site.visitAnyway`, `site.continueOverHTTP` and `site.clearData`.
    func runSiteCommand(_ invocation: CommandInvocation, _ context: CommandContext) async throws -> CommandResult {
        switch invocation.id {
        case .siteInfo:
            let id = try commandTab(invocation, context)
            // An agent reads its own tab's site; the popover is the user's (AR-02).
            guard !context.isAgent else { return try .json(await siteInfo(for: id, of: commandSession(context))) }
            return try await showSiteInfo(for: id)
        case .siteCertificate:
            try showCertificate()
        case .siteVisitAnyway:
            guard let page = selectedPage else { throw CommandError.unavailable("No page is open.") }
            try page.visitAnyway()
        case .siteContinueOverHTTP:
            guard let page = selectedPage else { throw CommandError.unavailable("No page is open.") }
            try page.continueOverHTTP()
        case .siteClearData:
            return CommandResult(try await clearSiteData())
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
        return CommandResult()
    }

    /// What Koru knows about a tab's site. Counting cookies asks the profile's cookie store.
    func siteInfo(for id: Tab.ID, of other: ProfileSession? = nil) async -> SiteInfo {
        let session = other ?? self.session
        let page = session.page(for: id)
        let state = page.state
        let url = state.certificateProblemURL ?? state.url ?? session.tabs.tab(id)?.url
        var cookieCount: Int?
        if let host = url?.host, url?.scheme?.hasPrefix("http") == true {
            let cookies = await session.dataStore.httpCookieStore.allCookies()
            cookieCount = cookies.filter { SiteAddress.cookieDomain($0.domain, matches: host) }.count
        }
        return SiteInfo(
            url: url,
            connection: state.security,
            certificate: page.certificateSummary,
            certificateProblem: state.certificateProblem,
            cookieCount: cookieCount,
            usesCamera: page.capturesCamera,
            usesMicrophone: page.capturesMicrophone
        )
    }

    /// `site.info` from the command bar or a click: the popover, and the same facts as JSON.
    func showSiteInfo(for id: Tab.ID) async throws -> CommandResult {
        let info = await siteInfo(for: id)
        if id != tabs.selectedID { select(id) }
        commandBar = nil
        // The popover hangs from the address in the sidebar.
        if !settings.isSidebarVisible { settings.isSidebarVisible = true }
        isSiteInfoShown = true
        return try .json(info)
    }

    /// Opens the system certificate viewer on the current site's certificate.
    func showCertificate() throws {
        guard let page = selectedPage else { throw CommandError.unavailable("No page is open.") }
        guard let trust = page.serverTrust else {
            throw CommandError.unavailable("This page has no certificate. Only HTTPS sites have one.")
        }
        isSiteInfoShown = false
        let panel = SFCertificatePanel.shared()
        if let window = page.webView.window ?? NSApp.keyWindow {
            panel?.beginSheet(for: window, modalDelegate: nil, didEnd: nil, contextInfo: nil, trust: trust, showGroup: true)
        } else {
            _ = panel?.runModal(for: trust, showGroup: true)
        }
    }

    /// Deletes the current site's cookies and website data in the active profile, then reloads.
    @discardableResult
    func clearSiteData() async throws -> String {
        guard let url = tabs.selected?.url, let host = url.host else { throw CommandError.unavailable("No website is open.") }
        let site = SiteAddress.site(of: host)
        let store = session.dataStore
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types).filter { SiteAddress.cookieDomain($0.displayName, matches: host) }
        await store.removeData(ofTypes: types, for: records)
        // Records group cookies by site; also remove any left for subdomains.
        let cookieStore = store.httpCookieStore
        for cookie in await cookieStore.allCookies() where SiteAddress.cookieDomain(cookie.domain, matches: host) {
            await cookieStore.deleteCookie(cookie)
        }
        selectedPage?.reload()
        return "Cleared cookies and data for \(site)."
    }
}

extension BrowserModel {
    static let siteSecurityCommands = [
        CommandRunner([.siteInfo, .siteCertificate, .siteVisitAnyway, .siteContinueOverHTTP, .siteClearData]) { model, invocation, source in
            try await model.runSiteCommand(invocation, model.commandContext(for: source))
        },
    ]
}
