import AppKit
import BrowserCore
import Foundation

/// Opening, closing, listing, moving and switching tabs.
extension BrowserModel {
    static let tabCommands = [
        CommandRunner([.tabsNew, .tabsOpen, .tabsPasteAndGo, .tabsList, .tabsClose, .tabsCloseDuplicates, .tabsReopen,
                       .tabsRecentlyClosed, .tabsNext, .tabsPrevious, .tabsRecentNext, .tabsRecentPrevious, .tabsEditAddress,
                       .tabsSelectPosition, .tabsMove]) { model, invocation, source in
            try await model.runTabCommand(invocation, from: source)
        },
    ]

    /// One implementation for the user and agents: the context gives the session, the tab and the
    /// tabs an agent may see. Agents open tabs in the background and get answers instead of UI (AR-02).
    private func runTabCommand(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        let context = commandContext(for: source)
        let session = commandSession(context)
        switch invocation.id {
        case .tabsNew:
            let text = invocation.string("text") ?? ""
            if let agentID = context.agent {
                guard !text.isEmpty else { throw CommandError.missingArgument("text") }
                return try agentOpen(text, inNewTab: true, as: agentID)
            }
            if !text.isEmpty { try openText(text, inNewTab: true) } else { newTab() }
        case .tabsOpen:
            let text = invocation.string("text") ?? ""
            let inNewTab = invocation.boolean("newTab") ?? false
            if let agentID = context.agent { return try agentOpen(text, inNewTab: inNewTab, as: agentID) }
            try openText(text, inNewTab: inNewTab)
        case .tabsPasteAndGo:
            try pasteAndGo()
        case .tabsList:
            return try .json(tabInfos(of: session).filter { context.mayUse($0.id) })
        case .tabsClose:
            let id = try commandTab(invocation, context)
            // The person pinned it: it stays, back on its page. An agent's close has no Undo.
            if context.isAgent {
                if !session.leavePinned(id) { session.close(id) }
            } else {
                close(id)
            }
        case .tabsCloseDuplicates:
            return try closeDuplicateTabs()
        case .tabsReopen:
            if let raw = invocation.string("id") { session.reopenClosedTab(try closedTabID(raw, in: session)) } else { session.reopenClosedTab() }
        case .tabsRecentlyClosed:
            if context.isAgent { return try .json(closedTabInfos(of: session)) }
            openCommandBar(.recentlyClosed)
        case .tabsNext:
            selectListedTab(offset: 1)
        case .tabsPrevious:
            selectListedTab(offset: -1)
        case .tabsRecentNext:
            try switchToRecentTab(step: 1)
        case .tabsRecentPrevious:
            try switchToRecentTab(step: -1)
        case .tabsEditAddress:
            openCommandBar(.currentTab)
        case .tabsSelectPosition:
            selectListedTab(position: try position(invocation))
        case .tabsMove:
            let id = try commandNamedTab(invocation.string("id"), context)
            session.moveTab(id, to: try index(invocation, count: session.tabs.tabs.count))
            if !context.isAgent, let folder = invocation.string("folder") { session.editFolders { $0.setFolder(of: id, to: folder) } }
            return try .json(tabInfos(of: session).filter { context.mayUse($0.id) })
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }

    /// ⌥⌘V: the clipboard's web address in a new tab, or its text searched. Searched even when it
    /// reads like another address: a page may have put data: or file: text there.
    private func pasteAndGo() throws {
        let url: URL?
        switch PasteAndGo.target(from: NSPasteboard.general.string(forType: .string)) {
        case .url(let address)?: url = address
        case .search(let query)?: url = settings.searchEngine.url(for: query)
        case nil: url = nil
        }
        guard let url else { throw CommandError.unavailable(String(localized: "The clipboard has no address or text to open.")) }
        commandBar = nil
        openInNewTab(url)
    }

    private func openText(_ text: String, inNewTab: Bool) throws {
        guard let url = settings.searchShortcuts.url(for: text) ?? AddressInput.url(for: text, searchEngine: settings.searchEngine) else {
            throw CommandError.invalidValue("address or search", text)
        }
        commandBar = nil
        // A page that's already open: go to its tab instead of opening it twice.
        if inNewTab, selectOpenTab(showing: url) { return }
        if inNewTab { openInNewTab(url) } else { go(to: text) }
    }
}
