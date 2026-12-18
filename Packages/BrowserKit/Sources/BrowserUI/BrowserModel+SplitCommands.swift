import BrowserCore
import Foundation

/// Split view's commands: two to four tabs side by side in one window.
extension BrowserModel {
    func runSplit(_ invocation: CommandInvocation) throws {
        switch invocation.id {
        case .splitOpen:
            let other = try invocation.string("id").map(tabID)
            _ = try requireSelected()
            guard openSplit(with: other) else { throw CommandError.unavailable("Open a second tab first.") }
        case .splitAdd:
            try addToSplit(invocation)
        case .splitClose:
            guard tabs.split != nil else { throw CommandError.unavailable("No split view is open.") }
            closeSplit()
        case .splitSwap:
            guard tabs.split != nil else { throw CommandError.unavailable("No split view is open.") }
            swapSplit()
        case .splitFocusOther:
            guard let split = tabs.visibleSplit, let selected = tabs.selectedID, let other = split.other(than: selected) else {
                throw CommandError.unavailable("No split view is on screen.")
            }
            select(other)
        case .splitResize:
            try resizeSplit(invocation)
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
        guard addToSplit(other, position: invocation.integer("position")) else { throw CommandError.unavailable("Open another tab first.") }
    }

    /// `position` and `by` are percents of the page's width. Neither evens the tabs out.
    private func resizeSplit(_ invocation: CommandInvocation) throws {
        guard let split = tabs.visibleSplit, let selected = tabs.selectedID, let focused = split.index(of: selected) else {
            throw CommandError.unavailable("No split view is on screen.")
        }
        let position = invocation.integer("position")
        let by = invocation.integer("by")
        guard position != nil || by != nil else { return equalizeSplit() }
        let divider = invocation.integer("divider") ?? split.divider(besideTabAt: focused) ?? 1
        guard let current = split.position(ofDivider: divider) else {
            throw CommandError.invalidValue("divider", "\(divider): 1 to \(split.count - 1)")
        }
        let target = position.map { Double($0) / 100 } ?? current + Double(by ?? 0) / 100
        resizeSplit(divider: divider, to: target)
    }
}

extension BrowserModel {
    static let splitCommands = [
        CommandRunner([.splitOpen, .splitAdd, .splitClose, .splitSwap, .splitFocusOther, .splitResize]) { model, invocation, _ in
            try model.runSplit(invocation)
            return CommandResult()
        },
    ]
}
