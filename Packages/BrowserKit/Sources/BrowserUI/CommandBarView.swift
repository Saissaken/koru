import AppKit
import BrowserCore
import SwiftUI

/// Covers the window while the command bar is open: a click outside closes it.
struct CommandBarOverlay: View {
    let model: BrowserModel

    var body: some View {
        GeometryReader { proxy in
            let top = max(60, proxy.size.height * 0.18)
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
                    // The results scroll instead of running past the window's bottom edge.
                    CommandBarView(model: model, state: state, maxListHeight: max(120, proxy.size.height - top - CommandBarView.fieldHeight - 24))
                        .frame(maxWidth: 620)
                        .padding(.horizontal, 24)
                        .padding(.top, top)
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
    static let fieldHeight: CGFloat = 52
    /// Space around and between the result rows.
    private static let listPadding: CGFloat = 8
    private static let rowSpacing: CGFloat = 2

    let model: BrowserModel
    let state: CommandBarState
    /// The tallest the result list may grow before it scrolls.
    let maxListHeight: CGFloat
    @State private var text = ""
    @State private var selection = 0
    /// The ranked results, worked out once per change of the text, never on hover or the arrows.
    @State private var items: [CommandSuggestion] = []
    /// The text `items` were ranked for.
    @State private var rankedText: String?
    /// What the first Esc cleared, so a ⌘T closed by the second one still comes back.
    @State private var clearedText: String?
    /// Bumped when the arrows move the selection, so the list scrolls to it (hover doesn't scroll).
    @State private var scrollRequest = 0
    @FocusState private var focused: Bool
    @Namespace private var highlight

    var body: some View {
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
                    .onSubmit { submit() }
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onExitCommand { escape() }
            }
            .padding(.horizontal, 16)
            .frame(height: Self.fieldHeight)

            if !items.isEmpty {
                Divider().opacity(0.5)
                results
            }
        }
        .motion(Motion.quick, value: items.count)
        // Rows scrolling past the bottom stay inside the rounded corners.
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        .onAppear {
            text = state.initialText
            // The first results come in with the bar, not as a second step that grows it.
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { rank(state.initialText) }
            focused = true
        }
        .task {
            // The field can only take focus once the bar is in the window: ask again after it is.
            try? await Task.sleep(for: .milliseconds(30))
            focused = true
            // Select the prefilled address so typing replaces it, as in Safari and Arc.
            if !state.initialText.isEmpty { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
        }
        .onChange(of: text) { _, new in
            if !new.isEmpty { clearedText = nil }
            selection = 0
            rank(new)
            model.commandBarTextChanged(new)
        }
        .onChange(of: selection) { _, index in announce(index) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("Command Bar")
    }

    private var results: some View {
        let keepsIcons = !model.isPrivate
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: Self.rowSpacing) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        SuggestionRow(suggestion: item, searchEngine: model.settings.searchEngine.name, isSelected: index == selection,
                                      shortcut: model.shortcutSymbols(for: item), highlight: highlight, keepsIconsOnDisk: keepsIcons)
                            .id(item.id)
                            .onTapGesture { model.perform(item) }
                            .onHover { if $0 { selection = index } }
                            .accessibilityAction(.default) { model.perform(item) }
                    }
                }
                .padding(Self.listPadding)
                // The highlight glides between rows as the arrows move it.
                .motion(Motion.quick, value: selection)
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
            // As tall as the rows, up to the space left in the window; past that it scrolls.
            .frame(height: min(listHeight, maxListHeight))
            .onChange(of: scrollRequest) { _, _ in
                guard items.indices.contains(selection) else { return }
                withAnimation(Motion.resolved(Motion.quick)) {
                    proxy.scrollTo(items[selection].id, anchor: selection == 0 ? UnitPoint.top : nil)
                }
            }
            .onChange(of: rankedText) { _, _ in
                if let first = items.first { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
    }

    /// The rows' own height: they have fixed heights, so no measuring pass is needed.
    private var listHeight: CGFloat {
        let rows = items.reduce(CGFloat(0)) { $0 + SuggestionRow.height(of: $1) }
        return rows + Self.rowSpacing * CGFloat(max(items.count - 1, 0)) + Self.listPadding * 2
    }

    private func rank(_ text: String) {
        guard text != rankedText else { return }
        rankedText = text
        items = model.suggestions(for: text)
    }

    /// Esc clears what was typed, as in Spotlight; Esc on an empty field, or on the address or
    /// draft the bar opened with, closes it. What the first Esc cleared still comes back if ⌘T opens
    /// again within a minute.
    private func escape() {
        if !text.isEmpty, text != state.initialText {
            clearedText = text
            text = ""
            return
        }
        if text.isEmpty, let clearedText { model.commandBarTextChanged(clearedText) }
        model.dismissCommandBar()
    }

    /// VoiceOver stays in the field while the arrows move: say which row is now selected.
    private func announce(_ index: Int) {
        guard items.indices.contains(index), NSWorkspace.shared.isVoiceOverEnabled else { return }
        let row = SuggestionRow(suggestion: items[index], searchEngine: model.settings.searchEngine.name, isSelected: true,
                                shortcut: nil, highlight: highlight)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: row.spokenText, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    private func move(_ step: Int) {
        guard !items.isEmpty else { return }
        selection = (selection + step + items.count) % items.count
        scrollRequest += 1
    }

    private func submit() {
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
    /// False in a private window: site icons it shows stay in memory.
    var keepsIconsOnDisk = true

    /// A row with a second line is taller; the list adds these up instead of measuring.
    static func height(of suggestion: CommandSuggestion) -> CGFloat {
        detail(of: suggestion) == nil ? 34 : 42
    }

    /// What VoiceOver reads for the row: its title, where it goes, and what Return does.
    var spokenText: String { [title, subtitle, hint].compactMap { $0 }.joined(separator: ", ") }

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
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
        .frame(height: Self.height(of: suggestion))
        .background {
            if isSelected {
                // The sidebar's selected-row card; it adds an edge with Increase Contrast.
                RowHighlight(isSelected: true)
                    .matchedGeometryEffect(id: "selectedSuggestion", in: highlight)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// The site's icon for tabs and history. A typed address keeps the globe: looking up an icon
    /// for every keystroke would contact sites the person hasn't opened yet.
    @ViewBuilder private var icon: some View {
        switch suggestion {
        case .switchToTab(_, _, let url?), .history(let url, _):
            FaviconView(url: url, size: 16, keepsOnDisk: keepsIconsOnDisk)
        default:
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(isSelected ? .primary : .secondary)
        }
    }

    private var symbol: String {
        switch suggestion {
        case .open: "globe"
        case .search: "magnifyingglass"
        case .switchToTab: "square.on.square"
        case .history: "clock"
        case .command(let entry): entry.descriptor.symbol
        }
    }

    private var title: String {
        switch suggestion {
        case .open(let url): AddressInput.display(url)
        case .search(let query): query
        case .switchToTab(_, let title, let url): title.isEmpty ? (url.map(AddressInput.display) ?? "") : title
        case .history(let url, let title): title.isEmpty ? AddressInput.display(url) : title
        case .command(let entry): entry.choiceTitle ?? String(localized: String.LocalizationValue(entry.descriptor.title))
        }
    }

    private var subtitle: String? { Self.detail(of: suggestion) }

    /// Where a tab or a page from history is: host and path, without the scheme.
    private static func detail(of suggestion: CommandSuggestion) -> String? {
        switch suggestion {
        case .switchToTab(_, _, let url): url.map(AddressInput.display)
        case .history(let url, _): AddressInput.display(url)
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
        case .command: String(localized: "Run")
        }
    }
}
