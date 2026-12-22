import BrowserCore
import Foundation

/// Keyboard shortcuts: every command can have keys, listed and changed in Settings, ⌘T, MCP and the CLI.
extension BrowserModel {
    func runShortcutCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .shortcutsList:
            return try .json(shortcuts.infos)
        case .shortcutsSet:
            let target = try shortcutTarget(invocation)
            let chord = try parseChord(invocation.string("key") ?? "")
            do {
                try shortcuts.add(chord, to: target, takingOver: invocation.boolean("takeOver") ?? false)
            } catch let error as ShortcutError {
                throw CommandError.unavailable(error.description)
            }
            return CommandResult("\(chord.text) now runs \(target.id).")
        case .shortcutsRemove:
            let target = try shortcutTarget(invocation)
            if let key = invocation.string("key") {
                let chord = try parseChord(key)
                guard shortcuts.chords(for: target).contains(chord) else {
                    throw CommandError.unavailable("\(target.id) doesn't use \(chord.text).")
                }
                shortcuts.remove(chord, from: target)
                return CommandResult("\(chord.text) no longer runs \(target.id).")
            }
            shortcuts.remove(from: target)
            return CommandResult("\(target.id) has no shortcut now.")
        default:
            guard invocation.string("command") != nil else {
                shortcuts.resetAll()
                return CommandResult("Every shortcut is back to Koru's defaults.")
            }
            let target = try shortcutTarget(invocation)
            shortcuts.reset(target)
            let keys = shortcuts.chords(for: target).map(\.text)
            return CommandResult(keys.isEmpty ? "\(target.id) has no default shortcut." : "\(target.id) uses \(keys.joined(separator: ", ")) again.")
        }
    }

    /// The command a shortcut command names, with its arguments, checked like any other run.
    private func shortcutTarget(_ invocation: CommandInvocation) throws -> CommandInvocation {
        let target = try CommandInvocation(CommandID(rawValue: invocation.string("command") ?? ""), argumentsJSON: invocation.string("arguments"))
        _ = try commands.validate(target)
        return target
    }

    private func parseChord(_ text: String) throws -> KeyChord {
        guard let chord = KeyChord(parsing: text) else { throw CommandError.unavailable(ShortcutError.invalidChord(text).description) }
        return chord
    }

    // MARK: For the UI

    /// The first key of a command in the command bar, like ⇧⌘T.
    func shortcutSymbols(for suggestion: CommandSuggestion) -> String? {
        guard case .command(let entry) = suggestion else { return nil }
        return shortcuts.chords(for: entry.invocation).first?.symbols
    }

    /// A command's first key, like ⌘S, for tooltips and hints. Follows the person's own keys.
    func shortcutSymbols(for id: CommandID) -> String? {
        shortcuts.chords(for: CommandInvocation(id)).first?.symbols
    }

    /// The keys that open the command bar (New Tab, ⌘T unless rebound), for hints in sentences.
    /// "the command bar" when New Tab has no keys, so a hint never names keys that do nothing.
    var commandBarKeys: String {
        shortcutSymbols(for: .tabsNew) ?? String(localized: "the command bar", comment: "Said in hints where the keys that open it would go, when it has none")
    }

    /// Every command a person can give keys to, in the order of the command list, for Settings.
    var shortcutRows: [ShortcutRow] {
        var rows: [ShortcutRow] = []
        var seen = Set<CommandInvocation>()
        func add(_ row: ShortcutRow) {
            if seen.insert(row.invocation).inserted { rows.append(row) }
        }
        for descriptor in commands.descriptors {
            let title = String(localized: String.LocalizationValue(descriptor.title))
            if let argument = descriptor.choiceArgument {
                for choice in shortcutChoices(for: descriptor) {
                    add(ShortcutRow(invocation: CommandInvocation(descriptor.id, [argument.name: choice.value]),
                                    title: choice.title, subtitle: title, symbol: descriptor.symbol))
                }
            } else if descriptor.showsInCommandBar {
                add(ShortcutRow(invocation: CommandInvocation(descriptor.id), title: title, subtitle: nil, symbol: descriptor.symbol))
            }
        }
        // Keys given over MCP or the CLI to commands the list above doesn't show.
        for binding in shortcuts.bindings + shortcuts.changed {
            add(ShortcutRow(invocation: binding.invocation, title: shortcutTitle(for: binding.invocation), subtitle: argumentsText(binding.invocation),
                            symbol: commands.descriptor(binding.invocation.id)?.symbol ?? "command"))
        }
        return rows
    }

    /// A command's name for people, like "Reload Page".
    func shortcutTitle(for invocation: CommandInvocation) -> String {
        if let row = shortcutRowsByInvocation[invocation] { return row.title }
        guard let descriptor = commands.descriptor(invocation.id) else { return invocation.id.rawValue }
        return String(localized: String.LocalizationValue(descriptor.title))
    }

    private var shortcutRowsByInvocation: [CommandInvocation: ShortcutRow] {
        var rows: [CommandInvocation: ShortcutRow] = [:]
        for descriptor in commands.descriptors {
            guard let argument = descriptor.choiceArgument else { continue }
            for choice in shortcutChoices(for: descriptor) {
                let invocation = CommandInvocation(descriptor.id, [argument.name: choice.value])
                rows[invocation] = ShortcutRow(invocation: invocation, title: choice.title, subtitle: nil, symbol: descriptor.symbol)
            }
        }
        return rows
    }

    private func argumentsText(_ invocation: CommandInvocation) -> String? {
        guard !invocation.arguments.isEmpty else { return nil }
        return invocation.arguments.keys.sorted().map { "\($0): \(invocation.arguments[$0]!)" }.joined(separator: ", ")
    }

    /// Choices that don't depend on what's on screen, so a key keeps meaning the same thing.
    private func shortcutChoices(for descriptor: CommandDescriptor) -> [CommandChoice] {
        switch descriptor.id {
        case .tabsSelectPosition:
            (1...9).map { CommandChoice(.integer($0), title: $0 == 9 ? String(localized: "Last Tab") : String(localized: "Tab \($0)")) }
        case .profilesSwitchPosition:
            (1...9).map { CommandChoice(.integer($0), title: String(localized: "Profile \($0)")) }
        case .profilesSwitch:
            profiles.profiles.map { CommandChoice(.string($0.id.uuidString), title: String(localized: "Switch to \($0.name)")) }
        case .featuresToggle:
            features.map { CommandChoice(.string($0.id), title: String(localized: "Turn \($0.displayName) On or Off")) }
        case .settingsSearchEngine:
            SearchEngine.builtIn.map { CommandChoice(.string($0.id), title: String(localized: "Search With \($0.name)")) }
        case .settingsHibernation:
            Hibernation.choices.map { minutes in
                CommandChoice(.integer(minutes), title: minutes == 0 ? String(localized: "Never Sleep Tabs") : String(localized: "Sleep Tabs After \(minutes) Minutes"))
            }
        case .profilesSetColor:
            ProfileColor.allCases.map { CommandChoice(.string($0.rawValue), title: String(localized: "Profile Color: \($0.displayName)")) }
        case .profilesSetSymbol:
            Profile.symbols.map { CommandChoice(.string($0), title: String(localized: "Profile Icon: \(Profile.symbolDisplayName($0))")) }
        case .settingsLockAfter:
            ProfileLock.afterChoices.map { CommandChoice(.integer($0), title: String(localized: "Lock After \($0) Minutes")) }
        case .settingsArchiveAfter:
            ArchiveAfter.allCases.map { CommandChoice(.string($0.rawValue), title: $0.choiceTitle) }
        case .updatesChannel:
            UpdateChannel.allCases.map { CommandChoice(.string($0.rawValue), title: $0 == .nightly ? String(localized: "Nightly Builds") : String(localized: "Stable Releases")) }
        case .sitesSetProfile, .sitesSetProfileForApp, .sitesClearProfileForApp, .permissionsSet, .permissionsOpenBlockedPopUp, .agentsProfile, .agentsRevoke, .profilesDelete, .downloadsStart, .downloadsOpen, .downloadsReveal, .downloadsCancel:
            []
        default:
            commandChoices(for: descriptor)
        }
    }
}

/// One line of Settings › Keyboard Shortcuts.
struct ShortcutRow: Identifiable, Hashable {
    var invocation: CommandInvocation
    var title: String
    var subtitle: String?
    var symbol: String
    var id: CommandInvocation { invocation }
}

extension BrowserModel {
    static let shortcutCommands = [
        CommandRunner([.shortcutsList, .shortcutsSet, .shortcutsRemove, .shortcutsReset]) { model, invocation, _ in try model.runShortcutCommand(invocation) },
    ]
}
