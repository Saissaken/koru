import BrowserCore

/// A group of commands and the code that runs them, declared in the file that holds that code
/// (`BrowserModel+Downloads.swift` declares `downloadCommands`, and so on). Adding a command to a
/// group touches its descriptor in `BuiltInCommands.swift` and this one file, nothing else.
///
/// `run(_:from:)` looks a command up here after features and app handlers, and before the
/// `runBuiltIn` switch, which keeps the commands not moved yet (AR-01 in ARCHITECTURE_REVIEW.md).
struct CommandRunner {
    let ids: [CommandID]
    let run: @MainActor (BrowserModel, CommandInvocation, CommandSource) async throws -> CommandResult

    init(_ ids: [CommandID], run: @escaping @MainActor (BrowserModel, CommandInvocation, CommandSource) async throws -> CommandResult) {
        self.ids = ids
        self.run = run
    }
}

extension BrowserModel {
    /// Every group of commands. A new group adds its list here once.
    private static var commandGroups: [[CommandRunner]] {
        [
            downloadCommands, privateCommands, userAgentCommands, pageWatchCommands, shortcutCommands,
            siteSecurityCommands, semanticSearchCommands, importCommands, signInCommands, permissionCommands,
            profileCommands, siteRuleCommands, settingCommands, searchShortcutCommands,
            tabSelectionCommands, pinnedTabCommands, libraryCommands, archiveCommands, sleepCommands, folderCommands,
            tabMenuCommands, containerCommands, soundAndZoomCommands, mediaCommands, splitCommands, agentControlCommands,
            tabCommands, pageCommands, libraryItemCommands, profileLockCommands, appCommands, screenshotCommands, askCommands,
            contactAutofillCommands,
        ]
    }

    /// The runner of each command, by id. A command in two groups stops the app at launch in
    /// debug builds, so the smoke test catches it.
    static let commandRunners: [CommandID: CommandRunner] = {
        var table: [CommandID: CommandRunner] = [:]
        for runner in commandGroups.joined() {
            for id in runner.ids {
                assert(table[id] == nil, "\(id) has two runners")
                table[id] = runner
            }
        }
        return table
    }()
}
