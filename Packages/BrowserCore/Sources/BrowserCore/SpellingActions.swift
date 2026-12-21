import Foundation

/// Edit › Spelling and Grammar: the standard Cocoa action each `spelling.*` command sends.
/// The page (or the text field you're typing in) does the work, as in every Mac app.
public enum SpellingActions {
    /// The command and its action, in the order of the menu.
    public static let all: [(command: CommandID, action: String)] = [
        (.spellingShowPanel, "showGuessPanel:"),
        (.spellingCheckNow, "checkSpelling:"),
        (.spellingWhileTyping, "toggleContinuousSpellChecking:"),
        (.spellingGrammar, "toggleGrammarChecking:"),
        (.spellingAutocorrect, "toggleAutomaticSpellingCorrection:"),
    ]

    /// The action's selector name for a command, or nil if it isn't a spelling command.
    public static func action(for command: CommandID) -> String? {
        all.first { $0.command == command }?.action
    }
}
