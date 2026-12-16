import BrowserCore
import Foundation

/// Split view's commands: two tabs side by side in one window.
extension BrowserModel {
    func runSplit(_ invocation: CommandInvocation) throws {
        switch invocation.id {
        case .splitOpen:
            let other = try invocation.string("id").map(tabID)
            _ = try requireSelected()
            guard openSplit(with: other) else { throw CommandError.unavailable("Open a second tab first.") }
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
        default:
            break
        }
    }
}
