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
    @State private var ranked: [CommandSuggestion] = []
    /// Pages related by meaning; they arrive a moment after the other lines.
    @State private var related: [CommandSuggestion] = []
    /// The text `items` were ranked for.
    @State private var rankedText: String?
    /// What the first Esc cleared, so a ⌘T closed by the second one still comes back.
    @State private var clearedText: String?
    /// Bumped when the arrows move the selection, so the list scrolls to it (hover doesn't scroll).
    @State private var scrollRequest = 0
    /// Safari's inline completion: what was typed, and the sites it can complete to (built as the bar opens).
    @State private var autofill = AddressAutofill()
    @State private var completion: AddressCompletion?
    /// The site Tab would search for what's typed ("amazon" → amazon.com), shown at the field's end.
    @State private var tabTarget: SearchShortcut?
    /// The site being searched after Tab: everything typed goes to its search.
    @State private var siteSearch: SearchShortcut?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    private var items: [CommandSuggestion] { SemanticRanking.merge(ranked, related: related) }

    private var placeholder: LocalizedStringKey {
        switch state.mode {
        case .recentlyClosed: "Search recently closed tabs"
        case .archived: "Search archived tabs"
        case .newTab, .currentTab: siteSearch == nil ? "Search or enter address" : ""
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if let siteSearch {
                    Text("Search \(siteSearch.name)")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.accentColor, in: Capsule())
                        .transition(.opacity)
                } else {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18))
                    .focused($focused)
                    // Addresses and searches: no autocorrect, as in Safari's address field.
                    .autocorrectionDisabled()
                    .accessibilityHint(Text("Up and Down Arrow choose a result, Return opens it."))
                    .onSubmit {
                        if model.assistant.isActive { model.confirmAsk() } else { submit() }
                    }
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    // Tab starts a search on the site typed: "amazon", Tab, then the words.
                    .onKeyPress(.tab) {
                        guard let tabTarget else { return .ignored }
                        startSiteSearch(tabTarget)
                        return .handled
                    }
                    // Delete on an empty field leaves the site's search, as in Chrome.
                    .onKeyPress(.delete) {
                        guard siteSearch != nil, text.isEmpty else { return .ignored }
                        endSiteSearch()
                        return .handled
                    }
                    .onExitCommand {
                        if model.assistant.isActive {
                            model.assistant.cancel()
                        } else if siteSearch != nil {
                            text = ""
                            endSiteSearch()
                        } else {
                            escape()
                        }
                    }
                if let tabTarget {
                    Text("Tab to search \(tabTarget.name)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: Capsule())
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: Self.fieldHeight)

            if model.assistant.isActive {
                Divider().opacity(0.5)
                CommandBarAskPanel(model: model)
            } else if !items.isEmpty {
                Divider().opacity(0.5)
                results
            }
        }
        .motion(Motion.quick, value: items.count)
        // Rows scrolling past the bottom stay inside the rounded corners.
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        .overlay { IntelligenceGlow(shape: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous), isActive: isThinking) }
        .motion(Motion.panel, value: model.assistant.phase)
        .onAppear {
            text = state.initialText
            autofill = AddressAutofill(text: state.initialText)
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
        .task {
            guard state.mode == .newTab || state.mode == .currentTab else { return }
            completion = await model.addressCompletion()
        }
        .onChange(of: text) { _, new in
            if !new.isEmpty { clearedText = nil }
            selection = 0
            // Results stay those of what was typed, with the filled-in site first; its echo changes nothing.
            if let full = completeAddress(new) { rank(new, completedTo: full) } else if new != autofill.filled { rank(new) }
            model.commandBarTextChanged(new)
            tabTarget = siteSearch == nil && (state.mode == .newTab || state.mode == .currentTab) ? model.tabSearchTarget(for: new) : nil
            // Typing something else goes back to the results.
            if let request = model.assistant.request, new.trimmingCharacters(in: .whitespacesAndNewlines) != request {
                model.assistant.cancel()
            }
        }
        // Get Apple's model ready as soon as the text reads like a request.
        .onChange(of: ranked.contains(where: \.isAsk)) { _, hasAsk in if hasAsk { model.assistant.prewarm() } }
        .task(id: text) { await findRelated(for: text) }
        .onChange(of: selection) { _, index in announce(index) }
        // New text, new first line: say it, as the arrows do, without cutting off the typing echo.
        .onChange(of: items.first?.id) { _, _ in announce(selection, priority: .medium) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("Command Bar")
        // VoiceOver's Escape closes it too, as Esc does from the keyboard.
        .accessibilityAction(.escape) {
            if model.assistant.isActive { model.assistant.cancel() } else { model.dismissCommandBar() }
        }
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
                            .transition(item.isRelated ? relatedTransition : .identity)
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

    /// Typing at the end fills in the rest of a visited site, selected, as Safari does: Return
    /// opens it, typing on replaces it, Delete removes it. Returns the text the field will show.
    private func completeAddress(_ new: String) -> String? {
        guard siteSearch == nil else { return nil }
        // Not built yet (a key in the first moments) or not an address bar: no fill-in, but what was typed still counts.
        guard let full = autofill.textChanged(new, completion: completion ?? AddressCompletion()) else { return nil }
        // After this change reaches the field editor, so the fill-in lands after it.
        Task { fillIn(full, after: new) }
        return full
    }

    private func fillIn(_ full: String, after typed: String) {
        let end = (typed as NSString).length
        let editor = NSApp.keyWindow?.firstResponder as? NSTextView
        // Typed on already: the newer text has its own fill-in coming.
        if let editor, editor.string != typed { return }
        guard let editor, !editor.hasMarkedText(), editor.selectedRange() == NSRange(location: end, length: 0) else {
            // An input method is composing, or the cursor isn't at the end: leave the field as it is.
            autofill.cancelFill()
            rank(text)
            return
        }
        let rest = String(full.dropFirst(typed.count))
        editor.insertText(rest, replacementRange: NSRange(location: end, length: 0))
        editor.setSelectedRange(NSRange(location: end, length: (rest as NSString).length))
    }

    /// Tab on "amazon": the field empties and everything typed searches the site.
    private func startSiteSearch(_ shortcut: SearchShortcut) {
        siteSearch = shortcut
        tabTarget = nil
        related = []
        autofill = AddressAutofill()
        text = ""
        selection = 0
        rank(text)
    }

    private func endSiteSearch() {
        siteSearch = nil
        selection = 0
        rank(text)
    }

    private func rank(_ text: String, completedTo full: String? = nil) {
        if let siteSearch {
            let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = "\u{1}\(siteSearch.keyword)\u{0}\(query)"
            guard key != rankedText else { return }
            rankedText = key
            ranked = query.isEmpty ? [] : [.searchSite(siteSearch, query: query)]
            return
        }
        let key = full.map { "\(text)\u{0}\($0)" } ?? text
        guard key != rankedText else { return }
        rankedText = key
        var found = model.suggestions(for: text)
        if let full, case .url(let url)? = AddressInput.resolve(full) {
            // The typed text's own address row gives way, and so does the same page from history.
            found.removeAll { if case .open = $0 { true } else if case .history(let page, _) = $0 { page == url } else { false } }
            found.insert(.open(url), at: 0)
        }
        ranked = found
    }

    /// Asks for pages related by meaning once typing pauses, and slides them in under the rest.
    /// The keyword lines never wait for it, and the selected line never moves.
    private func findRelated(for query: String) async {
        guard siteSearch == nil, SemanticRanking.wantsMeaning(query) else {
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
        if selection >= items.count { selection = 0 }
    }

    /// Related pages grow in from their top edge under the other lines (`.row`), a fade with Reduce Motion.
    private var relatedTransition: AnyTransition { reduceMotion ? .opacity : .row }

    private var isThinking: Bool {
        if case .thinking = model.assistant.phase { return true }
        return false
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
    private func announce(_ index: Int, priority: NSAccessibilityPriorityLevel = .high) {
        guard items.indices.contains(index), NSWorkspace.shared.isVoiceOverEnabled else { return }
        let row = SuggestionRow(suggestion: items[index], searchEngine: model.settings.searchEngine.name, isSelected: true,
                                shortcut: nil, highlight: highlight)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: row.spokenText, .priority: priority.rawValue])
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
        case .ask:
            SparkleIcon(isAnimating: false)
        case .switchToTab(_, _, let url?), .history(let url, _), .reopenTab(_, _, let url?), .restoreArchived(_, _, let url?):
            FaviconView(url: url, size: 16, keepsOnDisk: keepsIconsOnDisk)
        case .related:
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(Self.relatedGradient)
        default:
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(isSelected ? .primary : .secondary)
        }
    }

    private var symbol: String {
        switch suggestion {
        case .open: "globe"
        case .search, .searchSite: "magnifyingglass"
        case .switchToTab: "square.on.square"
        case .history: "clock"
        case .related: "sparkle"
        case .reopenTab: "arrow.uturn.backward"
        case .restoreArchived: "archivebox"
        case .ask: "sparkles"
        case .command(let entry): entry.descriptor.symbol
        }
    }

    private var title: String {
        switch suggestion {
        case .open(let url): AddressInput.display(url)
        case .search(let query), .searchSite(_, let query): query
        case .switchToTab(_, let title, let url), .reopenTab(_, let title, let url), .restoreArchived(_, let title, let url): title.isEmpty ? (url.map(AddressInput.display) ?? "") : title
        case .history(let url, let title), .related(let url, let title, _): title.isEmpty ? AddressInput.display(url) : title
        case .ask(let text): "“\(text)”"
        case .command(let entry): entry.choiceTitle ?? String(localized: String.LocalizationValue(entry.descriptor.title))
        }
    }

    private var subtitle: String? { Self.detail(of: suggestion) }

    /// Where a tab or a page from history is: host and path, without the scheme.
    private static func detail(of suggestion: CommandSuggestion) -> String? {
        switch suggestion {
        case .switchToTab(_, _, let url): url.map(AddressInput.display)
        case .history(let url, _): AddressInput.display(url)
        case .related(let url, _, _): String(localized: "Related · \(AddressInput.display(url))")
        case .reopenTab(_, _, let url): url.map { String(localized: "Closed · \(AddressInput.display($0))") } ?? String(localized: "Closed")
        case .restoreArchived(_, _, let url): url.map { String(localized: "Archived · \(AddressInput.display($0))") } ?? String(localized: "Archived")
        case .ask: String(localized: "Ask Koru · Apple Intelligence")
        case .searchSite(let shortcut, _): String(localized: "\(shortcut.keyword) · \(shortcut.name)")
        case .command(let entry) where entry.choiceTitle != nil: String(localized: String.LocalizationValue(entry.descriptor.title))
        default: nil
        }
    }

    private var hint: String {
        switch suggestion {
        case .open: String(localized: "Open")
        case .search: String(localized: "Search \(searchEngine)")
        case .searchSite(let shortcut, _): String(localized: "Search \(shortcut.name)")
        case .switchToTab: String(localized: "Switch to Tab")
        case .reopenTab: String(localized: "Reopen")
        case .restoreArchived: String(localized: "Restore")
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
