import BrowserCore
import Foundation
import WebKit

/// Developer tools: the console for agents, and caches.
extension BrowserModel {
    struct ConsoleReport: Encodable {
        var tab: UUID
        var url: URL?
        var entries: [ConsoleEntry]
        /// Older lines dropped because the log was full.
        var dropped: Int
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
        let types: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeFetchCache, WKWebsiteDataTypeOfflineWebApplicationCache]
        await session.dataStore.removeData(ofTypes: types, modifiedSince: .distantPast)
        return CommandResult("Caches are empty.")
    }
}
