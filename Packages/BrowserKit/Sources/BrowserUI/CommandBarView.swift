import AppKit
import BrowserCore
import SwiftUI

/// Covers the window while the command bar is open: a click outside closes it.
struct CommandBarOverlay: View {
    let model: BrowserModel

    var body: some View {
        if let state = model.commandBar {
            GeometryReader { proxy in
                ZStack(alignment: .top) {
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture { model.dismissCommandBar() }
                    CommandBarView(model: model, state: state)
                        .padding(.top, max(60, proxy.size.height * 0.18))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .transition(.opacity)
        }
    }
}

struct CommandBarView: View {
    let model: BrowserModel
    let state: CommandBarState
    @State private var text = ""
    @State private var selection = 0
    @FocusState private var focused: Bool

    private var suggestions: [CommandSuggestion] { model.suggestions(for: text) }

    var body: some View {
        let items = suggestions
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Search or enter address", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18))
                    .focused($focused)
                    .onSubmit {
                        if model.assistant.isActive { model.confirmAsk() } else { submit(items) }
                    }
                    .onKeyPress(.downArrow) { move(1, in: items); return .handled }
                    .onKeyPress(.upArrow) { move(-1, in: items); return .handled }
                    .onExitCommand {
                        if model.assistant.isActive { model.assistant.cancel() } else { model.dismissCommandBar() }
                    }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)

            if model.assistant.isActive {
                Divider().opacity(0.5)
                CommandBarAskPanel(model: model)
            } else if !items.isEmpty {
                Divider().opacity(0.5)
                VStack(spacing: 2) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        SuggestionRow(suggestion: item, searchEngine: model.settings.searchEngine.name, isSelected: index == selection,
                                      shortcut: model.shortcutSymbols(for: item))
                            .onTapGesture { model.perform(item) }
                            .onHover { if $0 { selection = index } }
                    }
                }
                .padding(8)
            }
        }
        .frame(width: 620)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        .overlay { IntelligenceGlow(shape: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous), isActive: isThinking) }
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: model.assistant.phase)
        .onAppear {
            text = state.initialText
            focused = true
        }
        .task {
            // The field can only take focus once the bar is in the window: ask again after it is.
            try? await Task.sleep(for: .milliseconds(30))
            focused = true
            // Select the prefilled address so typing replaces it, as in Safari and Arc.
            if !state.initialText.isEmpty { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
        }
        .onChange(of: text) { _, newText in
            selection = 0
            // Typing something else goes back to the results.
            if let request = model.assistant.request, newText.trimmingCharacters(in: .whitespacesAndNewlines) != request {
                model.assistant.cancel()
            }
        }
        // Get Apple's model ready as soon as the text reads like a request.
        .onChange(of: items.contains(where: \.isAsk)) { _, hasAsk in if hasAsk { model.assistant.prewarm() } }
    }

    private var isThinking: Bool {
        if case .thinking = model.assistant.phase { return true }
        return false
    }

    private func move(_ step: Int, in items: [CommandSuggestion]) {
        guard !items.isEmpty else { return }
        selection = (selection + step + items.count) % items.count
    }

    private func submit(_ items: [CommandSuggestion]) {
        guard items.indices.contains(selection) else { return }
        model.perform(items[selection])
    }
}

private struct SuggestionRow: View {
    let suggestion: CommandSuggestion
    let searchEngine: String
    let isSelected: Bool
    /// The command's first key, like ⇧⌘T, shown at all times so people learn it.
    let shortcut: String?

    var body: some View {
        HStack(spacing: 10) {
            if suggestion.isAsk {
                SparkleIcon(isAnimating: false)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .frame(width: 20)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(hint)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .opacity(isSelected ? 1 : 0)
            if let shortcut {
                Text(shortcut)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 10)
        .frame(height: subtitle == nil ? 34 : 42)
        .background(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).fill(.primary.opacity(isSelected ? 0.1 : 0)))
        .contentShape(Rectangle())
    }

    private var symbol: String {
        switch suggestion {
        case .open: "globe"
        case .search: "magnifyingglass"
        case .switchToTab: "square.on.square"
        case .history: "clock"
        case .ask: "sparkles"
        case .command(let entry): entry.descriptor.symbol
        }
    }

    private var title: String {
        switch suggestion {
        case .open(let url): url.absoluteString
        case .search(let query): query
        case .switchToTab(_, let title, let url): title.isEmpty ? (url?.absoluteString ?? "") : title
        case .history(let url, let title): title.isEmpty ? url.absoluteString : title
        case .ask(let text): "“\(text)”"
        case .command(let entry): entry.choiceTitle ?? String(localized: String.LocalizationValue(entry.descriptor.title))
        }
    }

    private var subtitle: String? {
        switch suggestion {
        case .switchToTab(_, _, let url): url?.host
        case .history(let url, _): url.host
        case .ask: String(localized: "Ask Koru · Apple Intelligence")
        case .command(let entry) where entry.choiceTitle != nil: String(localized: String.LocalizationValue(entry.descriptor.title))
        default: nil
        }
    }

    private var hint: String {
        switch suggestion {
        case .open: String(localized: "Open")
        case .search: String(localized: "Search \(searchEngine)")
        case .switchToTab: String(localized: "Switch to Tab")
        case .history: String(localized: "Open")
        case .ask: String(localized: "Ask")
        case .command: String(localized: "Run")
        }
    }
}
