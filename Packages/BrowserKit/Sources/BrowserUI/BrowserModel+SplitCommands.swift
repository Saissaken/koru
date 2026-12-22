import BrowserCore
import Foundation

/// Split view's commands: two to four tabs side by side in one window.
extension BrowserModel {
    func runSplit(_ invocation: CommandInvocation) throws {
        switch invocation.id {
        case .splitOpen:
            let other = try invocation.string("id").map(tabID)
            _ = try requireSelected()
            guard session.editTabs({ $0.openSplit(with: other) }) else { throw CommandError.unavailable("Open a second tab first.") }
        case .splitAdd:
            try addToSplit(invocation)
        case .splitClose:
            guard tabs.split != nil else { throw CommandError.unavailable("No split view is open.") }
            session.editTabs { $0.closeSplit() }
        case .splitSwap:
            guard tabs.split != nil else { throw CommandError.unavailable("No split view is open.") }
            session.editTabs { $0.swapSplit() }
        case .splitFocusOther:
            guard let split = tabs.visibleSplit, let selected = tabs.selectedID, let other = split.other(than: selected) else {
                throw CommandError.unavailable("No split view is on screen.")
            }
            select(other)
        case .splitResize:
            try resizeSplit(invocation)
        case .splitOpenLinkBeside:
            try openLinkBeside(invocation)
        case .splitSyncScroll:
            let on = invocation.boolean("on")
            guard session.editTabs({ $0.setSplitScrollSync(on) }) != nil else {
                throw CommandError.unavailable("No split view is on screen.")
            }
        default:
            break
        }
    }

    private func addToSplit(_ invocation: CommandInvocation) throws {
        let other = try invocation.string("id").map(tabID)
        let selected = try requireSelected()
        if let split = tabs.visibleSplit {
            guard !split.isFull else { throw CommandError.unavailable("A split view holds up to four tabs.") }
            if let other, split.contains(other) { throw CommandError.unavailable("That tab is already in the split view.") }
        }
        if other == selected { throw CommandError.unavailable("That tab is already on screen.") }
        let position = invocation.integer("position")
        guard session.editTabs({ $0.addToSplit(other, position: position) }) else { throw CommandError.unavailable("Open another tab first.") }
    }

    private func openLinkBeside(_ invocation: CommandInvocation) throws {
        let text = invocation.string("url") ?? ""
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw CommandError.invalidValue("url", text)
        }
        let selected = try requireSelected()
        let tab = Tab(url: url, containerID: tabs.tab(selected)?.containerID)
        guard let id = session.editTabs({ $0.openBeside(tab) }) else { throw CommandError.unavailable("A split view holds up to four tabs.") }
        // Start loading now, not when the window next lays out the new tab.
        _ = page(for: id)
    }

    /// Right-click a link › Open Link Beside, in a page on screen: beside that page's tab, which
    /// may not be the focused one in a split.
    func openLinkBeside(_ url: URL, from tab: Tab.ID) {
        if tabs.selectedID != tab, tabs.visibleIDs.contains(tab) { select(tab) }
        perform(CommandInvocation(.splitOpenLinkBeside, ["url": .string(url.absoluteString)]))
    }

    /// `position` and `by` are percents of the page's width. Neither evens the tabs out.
    private func resizeSplit(_ invocation: CommandInvocation) throws {
        guard let split = tabs.visibleSplit, let selected = tabs.selectedID, let focused = split.index(of: selected) else {
            throw CommandError.unavailable("No split view is on screen.")
        }
        let position = invocation.integer("position")
        let by = invocation.integer("by")
        guard position != nil || by != nil else { return session.editTabs { $0.equalizeSplit() } }
        let divider = invocation.integer("divider") ?? split.divider(besideTabAt: focused) ?? 1
        guard let current = split.position(ofDivider: divider) else {
            throw CommandError.invalidValue("divider", "\(divider): 1 to \(split.count - 1)")
        }
        let target = position.map { Double($0) / 100 } ?? current + Double(by ?? 0) / 100
        session.editTabs { $0.resizeSplit(divider: divider, to: target) }
    }
}

extension BrowserModel {
    static let splitCommands = [
        CommandRunner([.splitOpen, .splitAdd, .splitClose, .splitSwap, .splitFocusOther, .splitResize, .splitOpenLinkBeside, .splitSyncScroll]) { model, invocation, _ in
            try model.runSplit(invocation)
            return CommandResult()
        },
    ]
}
