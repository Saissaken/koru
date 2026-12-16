import BrowserCore
import SwiftUI

/// Rename Tab's field, in place of the row's title. Return or clicking away keeps the name;
/// Escape leaves it as it was. An empty name gives the tab back its page's title.
struct TabNameField: View {
    let rename: (String?) -> Void
    private let original: String
    @State private var text: String
    @State private var isDone = false
    @State private var hadFocus = false
    @FocusState private var focused: Bool

    init(name: String, rename: @escaping (String?) -> Void) {
        self.rename = rename
        original = name
        _text = State(initialValue: name)
    }

    var body: some View {
        TextField("Tab Name", text: $text)
            .textFieldStyle(.plain)
            .focused($focused)
            // A moment later: the command bar that ran Rename Tab is still giving the focus back.
            .task {
                try? await Task.sleep(for: .milliseconds(50))
                focused = true
                // A field that never got the focus couldn't be left with Escape: close it.
                try? await Task.sleep(for: .milliseconds(400))
                if !hadFocus { finish(keeping: false) }
            }
            .onSubmit { finish(keeping: true) }
            .onExitCommand { finish(keeping: false) }
            .onChange(of: focused) { _, isFocused in
                // Clicking away keeps the name, but only once the field had the focus.
                if isFocused { hadFocus = true } else if hadFocus { finish(keeping: true) }
            }
            .accessibilityLabel("Tab Name")
    }

    /// Ends editing once: Return, then the focus leaving, must not rename twice.
    private func finish(keeping: Bool) {
        guard !isDone else { return }
        isDone = true
        // Leaving the name untouched must not pin today's page title as the tab's name.
        rename(keeping && text != original ? String(text.prefix(TabMenu.maxTabNameLength)) : nil)
    }
}
