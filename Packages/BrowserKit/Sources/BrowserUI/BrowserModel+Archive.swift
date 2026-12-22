import BrowserCore
import Foundation

/// The Archive: tabs unused for a while close by themselves into a section at the bottom of the
/// sidebar, and ⌘T still finds them. See docs/features/archive.md.
extension BrowserModel {
    /// The Archive at the bottom of the sidebar, latest first.
    public var archivedTabs: [Tab] { session.archivedTabs }

    /// Closes tabs unused for longer than Settings says into each profile's Archive. Tabs agents
    /// work in stay. Runs with hibernation, about once a minute.
    public func archiveIdleTabs(now: Date = Date()) {
        let agents = profiles.agentWorkspaceID
        for (id, session) in profileStore.sessions {
            session.archiveIdleTabs(after: settings.archiveAfter, protecting: id == agents ? agent.tabs : [], now: now)
        }
    }

    /// `tabs.archive`, `tabs.restoreArchived` and `settings.archiveAfter`.
    func runArchiveCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .tabsArchive:
            let id = try invocation.string("id").map(tabID) ?? requireSelected()
            guard tabs.tab(id)?.isPinned != true else { throw CommandError.unavailable("Pinned tabs aren't archived. Unpin it first.") }
            session.archive(id)
            return CommandResult(String(localized: "Tab archived. Find it again in \(commandBarKeys)."))
        case .tabsRestoreArchived:
            guard let raw = invocation.string("id") else {
                openCommandBar(.archived)
                return CommandResult()
            }
            guard let id = UUID(uuidString: raw), session.restoreArchived(id) else { throw CommandError.invalidValue("archived tab id", raw) }
        case .settingsArchiveAfter:
            let raw = invocation.string("after") ?? ""
            guard let after = ArchiveAfter(argument: raw) else { throw CommandError.invalidValue("never, 12h, 1d or 1w", raw) }
            settings.archiveAfter = after
            archiveIdleTabs()
        default:
            break
        }
        return CommandResult()
    }
}

extension ArchiveAfter {
    /// How ⌘T and Settings › Keyboard Shortcuts name the choice.
    var choiceTitle: String {
        switch self {
        case .never: String(localized: "Never Archive Tabs")
        case .twelveHours: String(localized: "Archive Tabs After 12 Hours")
        case .day: String(localized: "Archive Tabs After a Day")
        case .week: String(localized: "Archive Tabs After a Week")
        }
    }
}

extension BrowserModel {
    static let archiveCommands = [
        CommandRunner([.tabsArchive, .tabsRestoreArchived, .settingsArchiveAfter]) { model, invocation, _ in try model.runArchiveCommand(invocation) },
    ]
}
