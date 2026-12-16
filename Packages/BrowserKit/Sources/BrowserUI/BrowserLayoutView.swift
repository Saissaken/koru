import AppKit
import BrowserCore
import Observation
import SwiftUI
import WebEngine

/// Lays out sidebar and page. Pure AppKit so the web view is hosted directly, without SwiftUI in between.
@MainActor
final class BrowserLayoutView: NSView {
    static let sidebarWidth: CGFloat = 240
    static let cardInset: CGFloat = 8

    var onChromeChange: (() -> Void)?

    private let model: BrowserModel
    private let background = NSVisualEffectView()
    private let sidebar: NSHostingView<SidebarView>
    /// The page, or two pages in a split view.
    private let card = PageArea()
    private let emptyState = NSHostingView(rootView: EmptyPageView())
    private let commandBar: NSHostingView<CommandBarOverlay>
    /// The web view shown in each card, left to right.
    private var hostedWebViews: [NSView?] = [nil, nil]
    /// The tab shown in each card, so a click on a card can select it.
    private var shownTabs: [Tab.ID?] = [nil, nil]
    private var clickMonitor: Any?
    private let whatsNew: NSHostingView<WhatsNewCard>
    private let downloadsPanel: NSHostingView<DownloadsPanel>
    private var layoutConstraints: [NSLayoutConstraint] = []

    init(model: BrowserModel) {
        self.model = model
        sidebar = NSHostingView(rootView: SidebarView(model: model))
        commandBar = NSHostingView(rootView: CommandBarOverlay(model: model))
        whatsNew = NSHostingView(rootView: WhatsNewCard(model: model))
        downloadsPanel = NSHostingView(rootView: DownloadsPanel(model: model))
        super.init(frame: .zero)

        background.material = .sidebar
        background.blendingMode = .behindWindow
        background.state = .followsWindowActiveState

        card.onResize = { [weak model] fraction in model?.resizeSplit(to: fraction) }

        sidebar.sizingOptions = []
        commandBar.sizingOptions = []
        for view in [background, sidebar, card, whatsNew, downloadsPanel, commandBar] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        embed(emptyState, in: card.cards[0])

        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),
            sidebar.topAnchor.constraint(equalTo: topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: Self.sidebarWidth),
            commandBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            commandBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            commandBar.topAnchor.constraint(equalTo: topAnchor),
            commandBar.bottomAnchor.constraint(equalTo: bottomAnchor),
            // A small card in the page's corner, above the page and below the command bar.
            whatsNew.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            whatsNew.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
            // Downloads in the top corner, where Safari puts them.
            downloadsPanel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            downloadsPanel.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
        ])
        track()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Re-runs `apply` every time a model property it reads changes.
    private func track() {
        withObservationTracking {
            applyLayout(settings: model.settings)
            showPages(model.tabs)
            showCommandBar(model.commandBar != nil)
            whatsNew.isHidden = model.whatsNew.isEmpty
            downloadsPanel.isHidden = !model.isShowingDownloads
        } onChange: {
            Task { @MainActor [weak self] in self?.track() }
        }
    }

    private func applyLayout(settings: BrowserSettings) {
        NSLayoutConstraint.deactivate(layoutConstraints)
        let visible = settings.isSidebarVisible
        let inset = visible ? Self.cardInset : 0
        let leading = settings.sidebarPosition == .leading
        // Window buttons sit at the top left: a right-hand sidebar needs a strip above the page for them.
        let top = visible ? (leading ? inset : 30) : 0

        var constraints = [
            card.topAnchor.constraint(equalTo: topAnchor, constant: top),
            card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
        ]
        if leading {
            constraints += [
                sidebar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: visible ? 0 : -Self.sidebarWidth),
                card.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
                card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            ]
        } else {
            constraints += [
                sidebar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: visible ? 0 : Self.sidebarWidth),
                card.trailingAnchor.constraint(equalTo: sidebar.leadingAnchor),
                card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            ]
        }
        layoutConstraints = constraints
        NSLayoutConstraint.activate(constraints)

        if window != nil {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.allowsImplicitAnimation = true
                layoutSubtreeIfNeeded()
            }
        }
        card.roundsSingleCard = visible
        onChromeChange?()
    }

    /// Shows the selected tab, and the tab beside it when the selected tab is in a split.
    private func showPages(_ tabs: TabList) {
        let split = tabs.visibleSplit
        let ids: [Tab.ID?] = split.map { [$0.leading, $0.trailing] } ?? [tabs.selectedID, nil]
        let webViews = ids.map { id in id.map { model.page(for: $0).webView as NSView } }
        for (index, webView) in webViews.enumerated() where webView !== hostedWebViews[index] {
            if let old = hostedWebViews[index], old.superview === card.cards[index] { old.removeFromSuperview() }
            if let webView { embed(webView, in: card.cards[index]) }
            hostedWebViews[index] = webView
        }
        let selectionChanged = shownTabs[card.focusedCard] != tabs.selectedID
        shownTabs = ids
        card.splitFraction = split?.fraction
        card.focusedCard = ids.firstIndex(of: tabs.selectedID) ?? 0
        emptyState.isHidden = webViews[0] != nil
        if selectionChanged, model.commandBar == nil, let webView = hostedWebViews[card.focusedCard] {
            window?.makeFirstResponder(webView)
        }
    }

    private var focusedWebView: NSView? { hostedWebViews[card.focusedCard] }

    /// A click on the other side of a split selects its tab. The click still reaches the page.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        guard newWindow != nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated { self?.selectCard(under: event) }
            return event
        }
    }

    private func selectCard(under event: NSEvent) {
        guard event.window === window, card.isSplit, model.commandBar == nil,
              let index = card.card(at: event.locationInWindow), index != card.focusedCard,
              let id = shownTabs[index] else { return }
        model.select(id)
    }

    /// Hidden when closed so it never takes clicks meant for the page.
    private func showCommandBar(_ open: Bool) {
        guard commandBar.isHidden == open else { return }
        commandBar.isHidden = !open
        if !open, let webView = focusedWebView { window?.makeFirstResponder(webView) }
    }

    private func embed(_ view: NSView, in container: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
    }

}

private struct EmptyPageView: View {
    var body: some View {
        Color(nsColor: .windowBackgroundColor)
    }
}
