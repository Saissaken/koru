import Foundation
import Testing
@testable import BrowserCore

struct SpellingActionsTests {
    @Test func everyCommandSendsTheStandardAction() {
        #expect(SpellingActions.action(for: .spellingShowPanel) == "showGuessPanel:")
        #expect(SpellingActions.action(for: .spellingCheckNow) == "checkSpelling:")
        #expect(SpellingActions.action(for: .spellingWhileTyping) == "toggleContinuousSpellChecking:")
        #expect(SpellingActions.action(for: .spellingGrammar) == "toggleGrammarChecking:")
        #expect(SpellingActions.action(for: .spellingAutocorrect) == "toggleAutomaticSpellingCorrection:")
        #expect(SpellingActions.action(for: .pagePrint) == nil)
        #expect(Set(SpellingActions.all.map(\.action)).count == SpellingActions.all.count)
    }

    @Test func commandsAreForPeopleOnly() throws {
        let catalog = CommandCatalog()
        for (id, _) in SpellingActions.all {
            let descriptor = try #require(catalog.descriptor(id))
            #expect(descriptor.availableToAgents == false)
            #expect(descriptor.arguments.isEmpty)
        }
    }

    @Test func panelAndCheckHaveTheMacKeys() {
        let shortcuts = Shortcuts()
        #expect(shortcuts.chords(for: CommandInvocation(.spellingShowPanel)).first == KeyChord(parsing: "cmd+:"))
        #expect(shortcuts.chords(for: CommandInvocation(.spellingCheckNow)).first == KeyChord(parsing: "cmd+;"))
    }
}
