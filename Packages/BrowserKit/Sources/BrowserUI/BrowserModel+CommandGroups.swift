import BrowserCore
import Foundation

/// Handlers for the command groups in BrowserCore's `Commands/` folder. Each group keeps its
/// handlers in `BrowserModel+<Group>Commands.swift`, in a `register<Group>Commands()` that calls
/// `handle(_:with:)` for each of its commands. They run through `run(_:from:)` like every other
/// command, so the agent rules (availableToAgents, pause) and private browsing apply to them.
extension BrowserModel {
    /// Called once, from `init`, before features attach and before the app or windows register
    /// their own handlers. One call per line, sorted by group name.
    func registerCommandGroups() {
    }
}
