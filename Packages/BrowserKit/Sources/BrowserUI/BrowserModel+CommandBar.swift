import BrowserCore
import Foundation

/// The command bar: opening and closing it, what it suggests as you type, and running a suggestion.
extension BrowserModel {
    public func openCommandBar(_ mode: CommandBarState.Mode) {
        let mode = tabs.isEmpty && mode == .currentTab ? .newTab : mode
        let text = mode == .currentTab ? (tabs.selected?.url?.absoluteString ?? "") : (commandBarDraft.text() ?? "")
        commandBarText = text
        assistant.cancel()
        assistant.refreshAvailability()
        commandBarIndex = nil
        commandBar = CommandBarState(mode: mode, initialText: text)
        prewarmSearchByMeaning()
    }

    /// Closes the command bar without opening anything. What was typed in ⌘T comes back if it
    /// opens again within a minute.
    public func dismissCommandBar() {
        assistant.cancel()
        if commandBar?.mode == .newTab { commandBarDraft.keep(commandBarText) }
        commandBar = nil
        commandBarIndex = nil
    }

    /// Sites typing in ⌘T completes to: this window's history and open tabs. Built off the main
    /// thread when the bar opens, so neither opening it nor the first key waits for it.
    public func addressCompletion() async -> AddressCompletion {
        let history = session.history.entries
        let open = tabs.tabs.compactMap(\.url)
        return await Task.detached(priority: .userInitiated) { AddressCompletion(history: history, openPages: open) }.value
    }

    /// The command bar's field, as typed, so a dismissed ⌘T can keep it.
    public func commandBarTextChanged(_ text: String) { commandBarText = text }

    public func suggestions(for text: String) -> [CommandSuggestion] {
        if commandBar?.mode == .recentlyClosed { return CommandBarSearch.closedTabs(matching: text, in: session.recentlyClosedTabs) }
        if commandBar?.mode == .archived { return CommandBarSearch.archivedTabs(matching: text, in: session.archivedTabs) }
        let found = addingAsk(to: searchSuggestions(for: text), for: text)
        guard let watch = typedWatchSuggestion(for: text) else { return found }
        return [watch] + found
    }

    private func searchSuggestions(for text: String) -> [CommandSuggestion] {
        let tabList = tabs
        let closed = session.recentlyClosedTabs
        let archived = session.archivedTabs
        // Nothing typed lists recent tabs and the pages you visit most: nothing to fold.
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CommandBarSearch.suggestions(for: text, tabs: tabList.tabs, excluding: tabList.selectedID, history: session.history, closed: closed)
        }
        let shortcuts = settings.searchShortcuts
        // Without the bar open (agents, the smoke test) there's no typing to reuse the folded text for.
        var results = commandBar == nil
            ? CommandBarSearch.suggestions(for: text, tabs: tabList.tabs, excluding: tabList.selectedID, commands: commandEntries,
                                           history: session.history, closed: closed, archived: archived, shortcuts: shortcuts)
            : CommandBarSearch.suggestions(for: text, in: currentCommandBarIndex(), closed: closed, archived: archived, shortcuts: shortcuts)
        // Typed a question: offer to ask the page, right after the best match.
        if AssistantQuestion.looksLikeQuestion(text), commandEntries.contains(where: { $0.invocation.id == .aiAsk }),
           let ask = AssistantQuestion.suggestion(for: text, in: commands) {
            results.insert(.command(ask), at: min(1, results.count))
        }
        return results
    }

    /// Folds tab, history and command text once per open of the bar. Tabs or history that change
    /// while it's open (a title arriving) are folded again; the commands are kept.
    private func currentCommandBarIndex() -> CommandBarIndex {
        let tabList = session.tabsWithLiveTitles
        let history = session.history
        let index: CommandBarIndex
        if let cached = commandBarIndex, commandBarIndexProfile == profiles.activeID {
            if cached.isCurrent(tabs: tabList.tabs, excluding: tabList.selectedID, history: history) { return cached }
            index = cached.updating(tabs: tabList.tabs, excluding: tabList.selectedID, history: history)
        } else {
            index = CommandBarIndex(tabs: tabList.tabs, excluding: tabList.selectedID, commands: commandEntries, history: history)
        }
        commandBarIndex = index
        commandBarIndexProfile = profiles.activeID
        return index
    }

    public func perform(_ suggestion: CommandSuggestion) {
        // Asking keeps the bar open: it shows the model thinking, then what will happen.
        if case .ask(let text) = suggestion { return startAsk(text) }
        let newTab = (commandBar?.mode ?? .newTab) == .newTab
        commandBar = nil
        commandBarDraft.clear()
        switch suggestion {
        case .switchToTab(let id, _, _):
            select(id)
        case .reopenTab(let id, _, _):
            session.reopenClosedTab(id)
        case .restoreArchived(let id, _, _):
            session.restoreArchived(id)
        case .open(let url), .history(let url, _):
            if openInRuleProfile(url) { return }
            session.open(url, inNewTab: newTab)
        case .related(let url, _, let tab):
            if let tab, tabs.tab(tab) != nil {
                select(tab)
            } else if !openInRuleProfile(url) {
                session.open(url, inNewTab: newTab)
            }
        case .search(let query):
            if let url = settings.searchEngine.url(for: query) { session.open(url, inNewTab: newTab) }
        case .searchSite(let shortcut, let query):
            // A site's own search is a visit to that site, so its profile rule applies.
            guard let url = shortcut.url(for: query), !openInRuleProfile(url) else { return }
            session.open(url, inNewTab: newTab)
        case .command(let entry):
            confirmThenPerform(entry.invocation)
        case .ask:
            break
        }
    }
}

public struct CommandBarState: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        /// ⌘T: results open in a new tab.
        case newTab
        /// ⌘L or a click on the address: results replace the current page.
        case currentTab
        /// `tabs.recentlyClosed`: only the closed tabs, to reopen one.
        case recentlyClosed
        /// `tabs.restoreArchived`: only the Archive, to open one again.
        case archived
    }

    public var mode: Mode
    public var initialText: String
}
