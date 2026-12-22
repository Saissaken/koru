import BrowserCore
import SwiftUI

/// The page card with no tab in it: what to do next, quietly.
struct EmptyPageView: View {
    let model: BrowserModel
    let window: WindowState

    var body: some View {
        let shown = model.content(of: window)
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            // The command bar opens over this on its own; say nothing twice. A tab that was just
            // opened shows this card until its page exists: blank, not "No Open Tabs".
            if model.commandBar == nil, shown.tabs.isEmpty {
                ContentUnavailableView {
                    Label("No Open Tabs", systemImage: "square.on.square.dashed")
                } description: {
                    if let keys = model.shortcutSymbols(for: .tabsNew) {
                        Text("Press \(keys) to open a page, search, or run any command.")
                    } else {
                        Text("Open a page, search, or run any command from the command bar.")
                    }
                } actions: {
                    // Read beside `tabs`: closing or reopening a tab changes both.
                    let canReopen = shown.tabs.isEmpty && shown.canReopenClosedTab
                    HStack(spacing: 8) {
                        Button("New Tab") { model.perform(CommandInvocation(.tabsNew)) }
                            .buttonStyle(.borderedProminent)
                        Button("Reopen Closed Tab") { model.perform(CommandInvocation(.tabsReopen)) }
                            .disabled(!canReopen)
                            .help(model.shortcutSymbols(for: .tabsReopen).map { Text("Reopen Closed Tab (\($0))") } ?? Text("Reopen Closed Tab"))
                    }
                }
                .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: model.commandBar == nil && shown.tabs.isEmpty)
    }
}
