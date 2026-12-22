import Foundation

/// How much history `history.clear` forgets: the pages last visited in the last hour, today,
/// today and yesterday, or all of it (the default, for agents' and the CLI's older calls).
public enum HistoryClearRange: String, CaseIterable, Sendable {
    case lastHour
    case today
    case todayAndYesterday
    case all

    /// The `range` argument, or `all` without one. Nil for a value that isn't a range.
    public init?(argument: String?) {
        guard let argument else { self = .all; return }
        let key = argument.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let range = Self.allCases.first(where: { $0.rawValue.lowercased() == key }) else { return nil }
        self = range
    }

    /// The first moment forgotten; nil for all of it.
    public func start(now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .lastHour: now.addingTimeInterval(-3600)
        case .today: calendar.startOfDay(for: now)
        case .todayAndYesterday: calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))
        case .all: nil
        }
    }
}

/// Commands that can't be taken back ask first when a person picks them: in a menu, in ⌘T or
/// in Settings. Agents and the `koru` CLI call `BrowserModel.run(_:)` directly and never see a
/// dialog. Commands with an Undo toast (closing tabs) don't ask: they can be undone instead.
public enum CommandConfirmation {
    public static let commands: Set<CommandID> = [.historyClear, .agentsDisconnect, .agentsRemoteStop, .agentsRevoke, .profilesDelete]

    /// Whether this invocation asks before it runs. Clearing one site's data is small and asks
    /// nothing; clearing every site's does.
    public static func asksFirst(_ invocation: CommandInvocation) -> Bool {
        if invocation.id == .privacyClearWebsiteData { return (invocation.string("site") ?? "").isEmpty }
        return commands.contains(invocation.id)
    }
}
