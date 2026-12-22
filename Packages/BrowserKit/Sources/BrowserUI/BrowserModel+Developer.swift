import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Developer tools: the console and network log for agents, caches, and responsive design mode.
extension BrowserModel {
    struct ConsoleReport: Encodable {
        var tab: UUID
        var url: URL?
        var entries: [ConsoleEntry]
        /// Older lines dropped because the log was full.
        var dropped: Int
        /// The page wrote every line.
        let untrusted = true
    }

    func readConsole(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession) throws -> CommandResult {
        let level: ConsoleEntry.Level?
        if let name = invocation.string("level") {
            guard let chosen = ConsoleEntry.Level(rawValue: name.lowercased()) else { throw CommandError.invalidValue("level", name) }
            level = chosen
        } else {
            level = nil
        }
        let limit = min(max(invocation.integer("limit") ?? 50, 1), ConsoleLog.capacity)
        let log = session.consoleLogs[id] ?? ConsoleLog()
        let report = ConsoleReport(tab: id, url: session.tabs.tab(id)?.url, entries: log.recent(limit, minimum: level), dropped: log.dropped)
        if invocation.boolean("clear") == true { session.clearConsole(id) }
        return try .json(report)
    }

    /// Removes the active profile's caches; cookies and site data stay.
    func emptyCaches() async -> CommandResult {
        await session.dataStore.removeData(ofTypes: WebEngine.cacheTypes, modifiedSince: .distantPast)
        return CommandResult("Caches are empty.")
    }

    /// Develop › Disable Caches: every page loads fresh until Koru quits. Turning it on empties
    /// the caches and reloads the page in front from the network.
    func disableCaches(_ invocation: CommandInvocation) async -> CommandResult {
        let disabled = invocation.boolean("on") ?? !WebEngine.cachesDisabled
        WebEngine.cachesDisabled = disabled
        areCachesDisabled = disabled
        guard disabled else { return CommandResult("Caches are on again.") }
        await session.dataStore.removeData(ofTypes: WebEngine.cacheTypes, modifiedSince: .distantPast)
        if let id = tabs.selectedID, let page = session.awakePage(id) { page.webView.reloadFromOrigin() }
        return CommandResult("Caches are off until you quit Koru. Pages load fresh.")
    }

    /// Responsive design mode: the selected tab at a device's size, centered in its card.
    func setResponsive(_ invocation: CommandInvocation) throws -> CommandResult {
        let id = try requireSelected()
        let choice: ResponsiveViewport.Choice
        do {
            choice = try ResponsiveViewport.choice(device: invocation.string("device"), width: invocation.integer("width"),
                                                   height: invocation.integer("height"), current: responsiveViewports[id])
        } catch let error as ResponsiveViewport.ParseError {
            throw CommandError.unavailable(error.description)
        }
        let page = self.page(for: id)
        switch choice {
        case .off:
            responsiveViewports[id] = nil
            applyResponsiveUserAgent(to: page, viewport: nil)
            return CommandResult("Back to the window's size.")
        case .set(let viewport):
            responsiveViewports[id] = viewport
            applyResponsiveUserAgent(to: page, viewport: viewport)
            return CommandResult(shortcutSymbols(for: .devResponsive).map { "\(viewport.label). Press \($0) to go back." } ?? "\(viewport.label).")
        }
    }

    /// iPhone sizes ask for mobile pages. Also called for every page on screen, so a page made
    /// again (after it slept or its web process ended) gets the iPhone user agent back.
    func applyResponsiveUserAgent(to page: PageController, viewport: ResponsiveViewport?) {
        let mobile = viewport?.asksForMobilePages == true
        page.userAgentOverride = mobile ? ResponsiveViewport.iPhoneUserAgent(safariVersion: WebEngine.safariVersion) : nil
    }

    func readNetwork(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession) async throws -> CommandResult {
        // A sleeping tab loaded nothing since it went to sleep; it isn't woken just to say so.
        let page = session.awakePage(id)
        let entries = await page?.networkEntries() ?? []
        let since = invocation.integer("since").map { Double($0) }
        let report = NetworkReport.make(from: entries, type: invocation.string("type"), contains: invocation.string("contains"),
                                        since: since, failedOnly: invocation.boolean("failed") ?? false,
                                        limit: invocation.integer("limit") ?? NetworkReport.defaultLimit, documentStatus: page?.documentStatus)
        return try .json(report)
    }
}

extension BrowserModel {
    static let developerCommands = [
        CommandRunner([.pageInspect, .devShowConsole, .devEmptyCaches, .devDisableCaches, .devResponsive, .devMode]) { model, invocation, _ in
            try await model.runDeveloperCommand(invocation)
        },
        // The user's tab or an agent's own, in the session the caller works in (AR-02).
        CommandRunner([.pageNetwork, .pageConsole]) { model, invocation, source in
            let context = model.commandContext(for: source)
            let session = model.commandSession(context)
            let id = try model.commandTab(invocation, context)
            if invocation.id == .pageNetwork { return try await model.readNetwork(invocation, in: id, of: session) }
            return try model.readConsole(invocation, in: id, of: session)
        },
    ]

    private func runDeveloperCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .pageInspect:
            try requirePage().showInspector()
        case .devShowConsole:
            try requirePage().showConsole()
        case .devEmptyCaches:
            return await emptyCaches()
        case .devDisableCaches:
            return await disableCaches(invocation)
        case .devResponsive:
            return try setResponsive(invocation)
        case .devMode:
            return setDeveloperMode(invocation)
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }
}
