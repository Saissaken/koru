import Foundation

// Going back to the version before the last update (`UpdateRollback`, run by the app).
extension CommandID {
    public static let updatesRollback: CommandID = "updates.rollback"
}

extension CommandCatalog {
    static let updateRollbackCommands: [CommandDescriptor] = [
        .init(.updatesRollback, title: "Go Back to Previous Version",
              summary: "When an update goes wrong: puts back the version you had before the last update and reopens Koru. Your profiles, tabs and settings stay. Updates skip the build you left until a newer one is out.",
              keywords: ["update", "rollback", "downgrade", "undo update", "previous", "older", "revert", "broken"],
              symbol: "clock.arrow.circlepath", availableToAgents: false),
    ]
}
