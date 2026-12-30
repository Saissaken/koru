import BrowserCore

/// A group of commands and the code that runs them, declared in the file that holds that code
/// (`BrowserModel+Downloads.swift` declares `downloadCommands`, and so on). Adding a command to a
/// group touches its descriptor in `BuiltInCommands.swift` and this one file, nothing else.
///
/// `run(_:from:)` looks a command up here after features and app handlers. A built-in command
/// with no runner is refused at run time and fails the smoke test (`commandsWithoutRunner`).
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
            tabSelectionCommands, pinnedTabCommands, sidebarPlaceCommands, libraryCommands, archiveCommands, sleepCommands, folderCommands,
            tabMenuCommands, containerCommands, soundAndZoomCommands, mediaCommands, splitCommands, agentControlCommands,
            tabCommands, pageCommands, libraryItemCommands, profileLockCommands, appCommands, screenshotCommands, askCommands,
            taskManagerCommands, developerCommands, contactAutofillCommands, askClaudeCommands, liveFolderCommands, tabLinkCommands, siteDataOnQuitCommands, tabNoteCommands, profileProxyCommands, windowCommands,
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

    /// Built-in commands nothing can run: no runner, no feature and no app or window handler.
    /// Empty once the app and its window are up; the smoke test checks it.
    var commandsWithoutRunner: [CommandID] {
        commands.descriptors.map(\.id).filter { id in
            Self.commandRunners[id] == nil && commandHandlers[id] == nil && !features.contains { $0.commandIDs.contains(id) }
        }
    }
}
