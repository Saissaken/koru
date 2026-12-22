import BrowserCore
import Foundation

/// Putting tabs to sleep on demand, without waiting for hibernation: `tabs.sleep` and
/// `tabs.sleepOthers`. See docs/features/sleep-tabs.md.
extension BrowserModel {
    func runSleepCommand(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        let id = try invocation.string("id").map(tabID) ?? requireSelected()
        let session = session
        let agentTabs = profiles.activeID == profiles.agentWorkspaceID ? agents.activity.focusedTabs : []
        switch invocation.id {
        case .tabsSleep:
            guard session.isAwake(id) else { return CommandResult(String(localized: "The tab is already asleep.")) }
            guard !agentTabs.contains(id) else { throw CommandError.unavailable("An agent is working in this tab.") }
            switch SleepNow.before(sleeping: id, in: session.tabs) {
            case .nothing: break
            case .show(let other): select(other)
            case .leaveSplit(let other):
                session.editTabs { $0.closeSplit() }
                select(other)
            case .keepAwake: throw CommandError.unavailable("Open another tab first: the tab on screen stays awake.")
            }
            guard await session.sleep([id]) == 1 else { throw CommandError.unavailable("The tab came back on screen, so it stays awake.") }
            return said(String(localized: "Tab is asleep. It reloads when you open it."), from: source)
        case .tabsSleepOthers:
            // Like Close Other Tabs: the tab you kept is the one on screen.
            if !session.tabs.visibleIDs.contains(id) { select(id) }
            let others = SleepNow.others(than: id, in: session.tabs, awake: session.awakeIDs, protected: agentTabs)
            let busy = await session.busyTabs(among: others)
            let slept = await session.sleep(others.filter { !busy.contains($0) })
            let text = if !busy.isEmpty {
                String(localized: "\(slept) tabs asleep. \(busy.count) stay awake: playing media or holding text you typed.")
            } else if slept == 0 {
                String(localized: "No other tab is awake.")
            } else {
                String(localized: "\(slept) tabs asleep.")
            }
            return said(text, from: source)
        default:
            return CommandResult()
        }
    }

    /// The sidebar's menu shows no answer of its own, so the person sees what happened in a toast.
    private func said(_ text: String, from source: CommandSource) -> CommandResult {
        if !source.isAgent { showToast(text, symbol: "moon.zzz") }
        return CommandResult(text)
    }
}

extension BrowserModel {
    static let sleepCommands = [
        CommandRunner([.tabsSleep, .tabsSleepOthers]) { model, invocation, source in try await model.runSleepCommand(invocation, from: source) },
        CommandRunner([.tabsShowLivePage]) { model, _, _ in try model.showLivePage() },
    ]
}

/// Sleeping tabs stay readable: the static copy a tab shows when it wakes (`SleepingCopies`).
extension BrowserModel {
    /// The copy on screen for a tab of the current profile, if any.
    func sleepingCopy(for id: Tab.ID) -> SleepingCopy? { session.sleepingCopies.shown[id] }

    /// Shows the live page instead of the tab's copy.
    func showLivePage(_ id: Tab.ID) { session.sleepingCopies.showLivePage(id) }

    /// `tabs.showLivePage`, for the tab you're looking at.
    func showLivePage() throws -> CommandResult {
        let id = try requireSelected()
        guard sleepingCopy(for: id) != nil else { throw CommandError.unavailable("The tab already shows its live page.") }
        showLivePage(id)
        return CommandResult()
    }
}
