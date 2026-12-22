import AppKit
import BrowserCore

/// Edit › Spelling and Grammar from ⌘T, the keys and the CLI. Menu items send the same actions
/// straight to what you're typing in; these commands do it too, and when the command bar still
/// has the keyboard, they go to the page.
extension BrowserWindowController {
    func registerSpellingCommands() {
        for (id, action) in SpellingActions.all {
            model.handle(id) { [weak self] _ in
                guard let self else { throw CommandError.unavailable("No window is open.") }
                return try self.sendSpellingAction(NSSelectorFromString(action))
            }
        }
    }

    private func sendSpellingAction(_ action: Selector) throws -> CommandResult {
        guard let window else { throw CommandError.unavailable("No window is open.") }
        let typingIn = window.firstResponder as? NSView
        let target: NSResponder? = if let typingIn, !layout.isInCommandBar(typingIn), typingIn.responds(to: action) {
            typingIn
        } else {
            model.selectedPage?.webView
        }
        guard let target, target.responds(to: action), NSApp.sendAction(action, to: target, from: nil) else {
            throw CommandError.unavailable("Click in a text field on the page first.")
        }
        return CommandResult()
    }
}
