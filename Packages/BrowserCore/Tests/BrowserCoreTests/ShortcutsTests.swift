import Foundation
import Testing
@testable import BrowserCore

@Suite struct KeyChordTests {
    @Test func parsesTextAndSymbols() throws {
        let chord = try #require(KeyChord(parsing: "cmd+shift+t"))
        #expect(chord.key == "t")
        #expect(chord.modifiers == [.command, .shift])
        #expect(chord.text == "shift+cmd+t")
        #expect(chord.symbols == "⇧⌘T")
        #expect(KeyChord(parsing: "⇧⌘T") == chord)
        #expect(KeyChord(parsing: "Command + Shift + T") == chord)
    }

    @Test func readsPlusAndShiftedSymbols() {
        #expect(KeyChord(parsing: "cmd++") == KeyChord(parsing: "shift+cmd+="))
        #expect(KeyChord(parsing: "cmd+}") == KeyChord("]", [.command, .shift]))
        #expect(KeyChord(parsing: "cmd+}")?.symbols == "⇧⌘]")
    }

    @Test func namedKeys() throws {
        let tab = try #require(KeyChord(parsing: "ctrl+shift+tab"))
        #expect(tab.key == "tab")
        #expect(tab.symbols == "⌃⇧⇥")
        #expect(KeyChord(parsing: "f5")?.isFunctionKey == true)
        #expect(KeyChord(parsing: "opt+Left")?.symbols == "⌥←")
    }

    @Test func rejectsNonsense() {
        #expect(KeyChord(parsing: "") == nil)
        #expect(KeyChord(parsing: "cmd+") == nil)
        #expect(KeyChord(parsing: "hyper+k") == nil)
        #expect(KeyChord(parsing: "cmd+banana") == nil)
    }

    @Test func needsCommandOrControl() {
        #expect(KeyChord(parsing: "cmd+k")?.hasEnoughModifiers == true)
        #expect(KeyChord(parsing: "ctrl+k")?.hasEnoughModifiers == true)
        #expect(KeyChord(parsing: "f6")?.hasEnoughModifiers == true)
        #expect(KeyChord(parsing: "shift+k")?.hasEnoughModifiers == false)
        #expect(KeyChord(parsing: "opt+k")?.hasEnoughModifiers == false)
    }

    @Test func codesAsText() throws {
        let chord = try #require(KeyChord(parsing: "ctrl+cmd+\\"))
        let data = try JSONEncoder().encode([chord])
        #expect(String(decoding: data, as: UTF8.self) == #"["ctrl+cmd+\\"]"#)
        #expect(try JSONDecoder().decode([KeyChord].self, from: data) == [chord])
    }
}

@Suite struct ShortcutsTests {
    func chord(_ text: String) -> KeyChord { KeyChord(parsing: text)! }
    let newTab = CommandInvocation(.tabsNew)
    let reload = CommandInvocation(.pageReload)
    let swap = CommandInvocation(.splitSwap)

    @Test func defaultsAreValidAndUnique() {
        let catalog = CommandCatalog(CommandCatalog.everyCommand)
        var seen = Set<KeyChord>()
        for binding in Shortcuts.defaults {
            #expect(!binding.chords.isEmpty, "\(binding.invocation.id) has a default that didn't parse")
            #expect((try? catalog.validate(binding.invocation)) != nil, "\(binding.invocation.id) isn't a valid command")
            for chord in binding.chords {
                #expect(seen.insert(chord).inserted, "\(chord) is used twice")
                #expect(Shortcuts.reserved[chord] == nil, "\(chord) is reserved")
                #expect(chord.hasEnoughModifiers)
            }
        }
    }

    @Test func defaultsRunTheUsualKeys() {
        let shortcuts = Shortcuts()
        #expect(shortcuts.invocation(for: chord("cmd+t")) == newTab)
        #expect(shortcuts.invocation(for: chord("cmd+}")) == CommandInvocation(.tabsNext))
        #expect(shortcuts.invocation(for: chord("cmd+9")) == CommandInvocation(.tabsSelectPosition, ["position": .integer(9)]))
        #expect(shortcuts.invocation(for: chord("cmd+k")) == nil)
        #expect(shortcuts.invocation(for: chord("cmd+shift+c")) == CommandInvocation(.tabsCopyLink))
        #expect(!shortcuts.isChanged(newTab))
    }

    @Test func addsAndRemovesKeys() throws {
        var shortcuts = Shortcuts()
        try shortcuts.add(chord("cmd+k"), to: swap)
        #expect(shortcuts.chords(for: swap) == [chord("cmd+k")])
        #expect(shortcuts.invocation(for: chord("cmd+k")) == swap)
        #expect(shortcuts.isChanged(swap))

        try shortcuts.add(chord("f5"), to: reload)
        #expect(shortcuts.chords(for: reload) == [chord("cmd+r"), chord("f5")])

        shortcuts.remove(chord("cmd+r"), from: reload)
        #expect(shortcuts.chords(for: reload) == [chord("f5")])
        #expect(shortcuts.invocation(for: chord("cmd+r")) == nil)

        shortcuts.remove(from: newTab)
        #expect(shortcuts.chords(for: newTab).isEmpty)
        #expect(shortcuts.invocation(for: chord("cmd+t")) == nil)
        #expect(!shortcuts.bindings.contains { $0.invocation == newTab })
        #expect(shortcuts.infos.contains { $0.command == .tabsNew && $0.keys.isEmpty })
    }

    @Test func refusesConflictsUnlessTakingOver() throws {
        var shortcuts = Shortcuts()
        #expect(throws: ShortcutError.conflict(chord("cmd+t"), newTab)) { try shortcuts.add(chord("cmd+t"), to: swap) }
        try shortcuts.add(chord("cmd+t"), to: swap, takingOver: true)
        #expect(shortcuts.invocation(for: chord("cmd+t")) == swap)
        #expect(shortcuts.chords(for: newTab).isEmpty)
    }

    @Test func refusesReservedAndBareKeys() {
        var shortcuts = Shortcuts()
        #expect(throws: ShortcutError.reserved(chord("cmd+q"), "Quit")) { try shortcuts.add(chord("cmd+q"), to: reload) }
        #expect(throws: ShortcutError.needsModifier(chord("shift+k"))) { try shortcuts.add(chord("shift+k"), to: reload) }
        #expect(shortcuts == Shortcuts())
    }

    @Test func addingTheSameKeyTwiceChangesNothing() throws {
        var shortcuts = Shortcuts()
        try shortcuts.add(chord("cmd+r"), to: reload)
        #expect(shortcuts.changed.isEmpty)
    }

    @Test func resetsOneOrAll() throws {
        var shortcuts = Shortcuts()
        try shortcuts.add(chord("cmd+r"), to: swap, takingOver: true)
        try shortcuts.add(chord("f6"), to: newTab)
        shortcuts.reset(reload)
        // Reload gets ⌘R back, and Swap Split Sides loses it.
        #expect(shortcuts.chords(for: reload) == [chord("cmd+r")])
        #expect(shortcuts.chords(for: swap).isEmpty)
        #expect(shortcuts.chords(for: newTab) == [chord("cmd+t"), chord("f6")])

        shortcuts.reset(newTab)
        #expect(!shortcuts.isChanged(newTab))
        #expect(shortcuts.changed.isEmpty)

        try shortcuts.add(chord("f7"), to: reload)
        shortcuts.resetAll()
        #expect(shortcuts == Shortcuts())
    }

    @Test func bindsCommandsWithArguments() throws {
        var shortcuts = Shortcuts()
        let work = try CommandInvocation(.profilesSwitch, argumentsJSON: #"{"profile":"Work"}"#)
        #expect(work.string("profile") == "Work")
        try shortcuts.add(chord("ctrl+opt+w"), to: work)
        #expect(shortcuts.invocation(for: chord("ctrl+opt+w")) == work)
        #expect(throws: CommandError.self) { try CommandInvocation(.profilesSwitch, argumentsJSON: "[1]") }
        #expect(try CommandInvocation(.tabsNew, argumentsJSON: "  ") == CommandInvocation(.tabsNew))
    }

    @Test func storesOnlyChanges() throws {
        var shortcuts = Shortcuts()
        try shortcuts.add(chord("cmd+k"), to: swap)
        shortcuts.remove(from: newTab)
        let data = try JSONEncoder().encode(shortcuts)
        let decoded = try JSONDecoder().decode(Shortcuts.self, from: data)
        #expect(decoded == shortcuts)
        #expect(decoded.changed.count == 2)
        #expect(try JSONDecoder().decode(Shortcuts.self, from: Data("{}".utf8)) == Shortcuts())
    }

    @Test func agentsCantGiveKeysToUserOnlyCommands() {
        let catalog = CommandCatalog()
        // A key runs as the user: binding one would let an agent run what it may not.
        for id: CommandID in [.agentsShareSignIn, .permissionsSet, .profilesSwitch, .downloadsOpen, .updatesChannel] {
            #expect(catalog.descriptor(id)?.availableToAgents == false)
            #expect(!catalog.agentMayChangeKeys(of: CommandInvocation(id)), "\(id)")
        }
        #expect(catalog.agentMayChangeKeys(of: CommandInvocation(.tabsCopyLink)))
        #expect(!catalog.agentMayChangeKeys(of: CommandInvocation("no.suchCommand")))
    }

    @Test func aKeyTheUserGaveStaysTheirsWhenItBecomesADefault() throws {
        let chord = try #require(KeyChord(parsing: "cmd+y"))
        let shortcuts = Shortcuts(changed: [ShortcutBinding(CommandInvocation(.splitOpen), [chord])])
        #expect(shortcuts.invocation(for: chord) == CommandInvocation(.splitOpen))
        #expect(shortcuts.chords(for: CommandInvocation(.libraryShow)).isEmpty)
        #expect(Shortcuts().invocation(for: chord) == CommandInvocation(.libraryShow))
    }

        @Test func shortcutsPaneIsFound() {
        #expect(SettingsPane.matching("hotkeys") == [.shortcuts])
        #expect(SettingsPane.matching("keyboard shortcuts") == [.shortcuts])
    }

    /// FUZZ-14: a lone combining mark as the key joined the "+" before it, so the saved shortcut read back as nothing.
    @Test func keysThatJoinThePlusAreRefused() {
        #expect(KeyChord(parsing: "alt + \u{031F}") == nil)
        #expect(KeyChord(parsing: "cmd+\u{0301}") == nil)
        #expect(KeyChord(parsing: "cmd+\u{00E9}")?.text == "cmd+\u{00E9}")
    }
}
