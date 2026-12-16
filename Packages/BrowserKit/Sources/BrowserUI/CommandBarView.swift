import AppKit
import BrowserCore
import SwiftUI

/// Covers the window while the command bar is open: a click outside closes it.
struct CommandBarOverlay: View {
    let model: BrowserModel

    var body: some View {
        GeometryReader { proxy in
            // Two separate views so each one's transition runs: the catcher fades, the bar rises.
            ZStack(alignment: .top) {
                if model.commandBar != nil {
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture { model.dismissCommandBar() }
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
                if let state = model.commandBar {
                    CommandBarView(model: model, state: state)
                        .frame(maxWidth: 620)
                        .padding(.horizontal, 24)
                        .padding(.top, max(60, proxy.size.height * 0.18))
                        // It rises a little out of the page and settles; closing reverses it.
                        .transition(Motion.reducesMotion ? .opacity
                            : .scale(scale: 0.96, anchor: .top).combined(with: .offset(y: -6)).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .motion(Motion.panel, value: model.commandBar != nil)
    }
}

struct CommandBarView: View {
    let model: BrowserModel
    let state: CommandBarState
    @State private var text = ""
    @State private var selection = 0
    /// Pages related by meaning; they arrive a moment after the other lines.
    @State private var related: [CommandSuggestion] = []
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    private var suggestions: [CommandSuggestion] { SemanticRanking.merge(model.suggestions(for: text), related: related) }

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
                    // Addresses and searches: no autocorrect, as in Safari's address field.
                    .autocorrectionDisabled()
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
                                      shortcut: model.shortcutSymbols(for: item), highlight: highlight)
                            .onTapGesture { model.perform(item) }
                            .onHover { if $0 { selection = index } }
                            .transition(item.isRelated ? relatedTransition : .identity)
                            .accessibilityAction(.default) { model.perform(item) }
                    }
                }
                .padding(8)
                // The highlight glides between rows as the arrows move it.
                .motion(Motion.quick, value: selection)
            }
        }
        .motion(Motion.quick, value: items.count)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        .overlay { IntelligenceGlow(shape: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous), isActive: isThinking) }
        .motion(Motion.panel, value: model.assistant.phase)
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
            model.commandBarTextChanged(newText)
            // Typing something else goes back to the results.
            if let request = model.assistant.request, newText.trimmingCharacters(in: .whitespacesAndNewlines) != request {
                model.assistant.cancel()
            }
        }
        // Get Apple's model ready as soon as the text reads like a request.
        .onChange(of: items.contains(where: \.isAsk)) { _, hasAsk in if hasAsk { model.assistant.prewarm() } }
        .task(id: text) { await findRelated(for: text) }
        .onChange(of: selection) { _, index in announce(items, index) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("Command Bar")
    }

    /// Asks for pages related by meaning once typing pauses, and slides them in under the rest.
    /// The keyword lines never wait for it, and the selected line never moves.
    private func findRelated(for query: String) async {
        guard SemanticRanking.wantsMeaning(query) else {
            if !related.isEmpty { related = [] }
            return
        }
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        let found = await model.relatedSuggestions(for: query)
        guard !Task.isCancelled, found != related else { return }
        withAnimation(reduceMotion ? Motion.fade : Motion.standard) {
            related = found
        }
        if selection >= suggestions.count { selection = 0 }
    }

    /// Related pages grow in from their top edge under the other lines (`.row`), a fade with Reduce Motion.
    private var relatedTransition: AnyTransition { reduceMotion ? .opacity : .row }

    private var isThinking: Bool {
        if case .thinking = model.assistant.phase { return true }
        return false
    }

    /// VoiceOver stays in the field while the arrows move: say which row is now selected.
    private func announce(_ items: [CommandSuggestion], _ index: Int) {
        guard items.indices.contains(index), NSWorkspace.shared.isVoiceOverEnabled else { return }
        let row = SuggestionRow(suggestion: items[index], searchEngine: model.settings.searchEngine.name, isSelected: true,
                                shortcut: nil, highlight: highlight)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: row.spokenText, .priority: NSAccessibilityPriorityLevel.high.rawValue])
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
    let highlight: Namespace.ID

    /// What VoiceOver reads for the row: its title, where it goes, and what Return does.
    var spokenText: String { [title, subtitle, hint].compactMap { $0 }.joined(separator: ", ") }

    var body: some View {
        HStack(spacing: 10) {
            if suggestion.isAsk {
                SparkleIcon(isAnimating: false)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .frame(width: 20)
                    .foregroundStyle(suggestion.isRelated ? AnyShapeStyle(Self.relatedGradient) : AnyShapeStyle(isSelected ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary))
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
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
                    .fill(.primary.opacity(0.1))
                    .modifier(ContrastEdge())
                    .matchedGeometryEffect(id: "selectedSuggestion", in: highlight)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var symbol: String {
        switch suggestion {
        case .open: "globe"
        case .search: "magnifyingglass"
        case .switchToTab: "square.on.square"
        case .history: "clock"
        case .related: "sparkle"
        case .ask: "sparkles"
        case .command(let entry): entry.descriptor.symbol
        }
    }

    private var title: String {
        switch suggestion {
        case .open(let url): url.absoluteString
        case .search(let query): query
        case .switchToTab(_, let title, let url): title.isEmpty ? (url?.absoluteString ?? "") : title
        case .history(let url, let title), .related(let url, let title, _): title.isEmpty ? url.absoluteString : title
        case .ask(let text): "“\(text)”"
        case .command(let entry): entry.choiceTitle ?? String(localized: String.LocalizationValue(entry.descriptor.title))
        }
    }

    private var subtitle: String? {
        switch suggestion {
        case .switchToTab(_, _, let url): url?.host
        case .history(let url, _): url.host
        case .related(let url, _, _): String(localized: "Related · \(url.host ?? url.absoluteString)")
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
        case .related(_, _, let tab): if tab == nil { String(localized: "Open") } else { String(localized: "Switch to Tab") }
        case .ask: String(localized: "Ask")
        case .command: String(localized: "Run")
        }
    }

    /// The sparkle of a page found by meaning: a soft blue to purple, like the system's intelligence features.
    private static var relatedGradient: LinearGradient {
        LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private extension CommandSuggestion {
    var isRelated: Bool {
        if case .related = self { return true }
        return false
    }
}

/// An edge on the selected row when Increase Contrast is on, so selection never rests on a faint fill.
private struct ContrastEdge: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).strokeBorder(.primary.opacity(0.45))
            }
        }
    }
}
