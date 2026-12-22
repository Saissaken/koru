import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Commands that can't be taken back ask first when a person picks them: in a menu, in ⌘T or in
/// Settings (`CommandConfirmation` says which). Agents and the `koru` CLI call `run(_:)` and never
/// see a dialog; this is only for `perform`'s callers.
extension BrowserModel {
    /// Asks before running a command that can't be undone, then runs it like `perform`. Commands
    /// that don't ask run at once. The sheet goes on `window`, or the key window.
    public func confirmThenPerform(_ invocation: CommandInvocation, in window: NSWindow? = nil, showsResult: Bool = true) {
        guard CommandConfirmation.asksFirst(invocation) else { return perform(invocation, showsResult: showsResult) }
        Task { @MainActor [weak self] in
            guard let self, let confirmed = await confirm(invocation, in: window ?? NSApp.keyWindow) else { return }
            perform(confirmed, showsResult: true)
        }
    }

    /// Shows the question; returns the invocation to run (with the range picked, for history),
    /// or nil when the person cancels.
    private func confirm(_ invocation: CommandInvocation, in window: NSWindow?) async -> CommandInvocation? {
        let alert = NSAlert()
        alert.alertStyle = .warning
        var rangePicker: NSPopUpButton?
        switch invocation.id {
        case .historyClear:
            alert.messageText = String(localized: "Clear History?")
            alert.informativeText = String(localized: "Pages visited in this profile in that time are forgotten. This can't be undone.")
            alert.addButton(withTitle: String(localized: "Clear History"))
            let picker = Self.historyRangePicker(selecting: HistoryClearRange(argument: invocation.string("range")) ?? .all)
            alert.accessoryView = picker
            rangePicker = picker
        case .agentsDisconnect:
            alert.messageText = String(localized: "Disconnect Every Agent?")
            alert.informativeText = String(localized: "Connected apps can no longer control Koru, and the MCP server turns off. You can connect them again in Settings › Agents.")
            alert.addButton(withTitle: String(localized: "Disconnect"))
        case .agentsRemoteStop:
            alert.messageText = String(localized: "Disconnect ChatGPT?")
            alert.informativeText = String(localized: "ChatGPT's connector address stops working at once.")
            alert.addButton(withTitle: String(localized: "Disconnect"))
        case .agentsRevoke:
            let name = agents.access.client(matching: invocation.string("client") ?? "")?.name ?? String(localized: "this app")
            alert.messageText = String(localized: "Revoke \(name)?")
            alert.informativeText = String(localized: "\(name) can no longer control Koru. Connect it again in Settings › Agents to bring it back.")
            alert.addButton(withTitle: String(localized: "Revoke"))
        case .profilesDelete:
            let name = profiles.find(invocation.string("profile") ?? "")?.name ?? String(localized: "this profile")
            alert.messageText = String(localized: "Delete \(name)?")
            alert.informativeText = String(localized: "Its tabs, sign-ins, cookies and website data are removed from this Mac.")
            alert.addButton(withTitle: String(localized: "Delete Profile"))
        default:
            alert.messageText = String(localized: "Clear cookies and website data for every site in this profile?")
            alert.informativeText = String(localized: "You'll be signed out of sites in this profile. Other profiles keep theirs.")
            alert.addButton(withTitle: String(localized: "Clear"))
        }
        alert.buttons.first?.hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window { await alert.beginSheetModal(for: window) } else { alert.runModal() }
        guard response == .alertFirstButtonReturn else { return nil }
        var confirmed = invocation
        let ranges = HistoryClearRange.allCases
        if let rangePicker, ranges.indices.contains(rangePicker.indexOfSelectedItem) {
            confirmed.arguments["range"] = .string(ranges[rangePicker.indexOfSelectedItem].rawValue)
        }
        return confirmed
    }

    private static func historyRangePicker(selecting range: HistoryClearRange) -> NSPopUpButton {
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 220, height: 26), pullsDown: false)
        picker.addItems(withTitles: HistoryClearRange.allCases.map(\.title))
        picker.selectItem(at: HistoryClearRange.allCases.firstIndex(of: range) ?? 0)
        picker.setAccessibilityLabel(String(localized: "Time to clear"))
        return picker
    }

    /// `history.clear`: all of the profile's history, or the pages of the last hour or days.
    func clearHistory(_ invocation: CommandInvocation) throws -> CommandResult {
        let argument = invocation.string("range")
        guard let range = HistoryClearRange(argument: argument) else { throw CommandError.invalidValue("range", argument ?? "") }
        guard let start = range.start(now: Date()) else {
            session.clearHistory()
            FaviconStore.shared.clear()
            return CommandResult(String(localized: "History cleared."))
        }
        let removed = session.clearHistory(since: start)
        guard !removed.isEmpty else { return CommandResult(String(localized: "No pages visited in that time.")) }
        FaviconStore.shared.forget(removed.map(\.url), keeping: session.history.entries.map(\.url))
        return CommandResult(String(localized: "Forgot \(removed.count) pages."))
    }
}

extension HistoryClearRange {
    /// The choice in the Clear History dialog.
    var title: String {
        switch self {
        case .lastHour: String(localized: "The Last Hour")
        case .today: String(localized: "Today")
        case .todayAndYesterday: String(localized: "Today and Yesterday")
        case .all: String(localized: "All History")
        }
    }
}
