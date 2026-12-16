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
    static let cornerRadius: CGFloat = 10

    var onChromeChange: (() -> Void)?

    private let model: BrowserModel
    private let background = NSVisualEffectView()
    private let sidebar: NSHostingView<SidebarView>
    private let card = NSView()
    private let emptyState = NSHostingView(rootView: EmptyPageView())
    private let commandBar: NSHostingView<CommandBarOverlay>
    private let whatsNew: NSHostingView<WhatsNewCard>
    private weak var hostedWebView: NSView?
    private var layoutConstraints: [NSLayoutConstraint] = []

    init(model: BrowserModel) {
        self.model = model
        sidebar = NSHostingView(rootView: SidebarView(model: model))
        commandBar = NSHostingView(rootView: CommandBarOverlay(model: model))
        whatsNew = NSHostingView(rootView: WhatsNewCard(model: model))
        super.init(frame: .zero)

        background.material = .sidebar
        background.blendingMode = .behindWindow
        background.state = .followsWindowActiveState

        card.wantsLayer = true
        card.layer?.masksToBounds = true
        card.layer?.cornerCurve = .continuous
        card.layer?.borderColor = NSColor.separatorColor.cgColor

        sidebar.sizingOptions = []
        commandBar.sizingOptions = []
        for view in [background, sidebar, card, whatsNew, commandBar] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        embed(emptyState, in: card)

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
        ])
        track()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Re-runs `apply` every time a model property it reads changes.
    private func track() {
        withObservationTracking {
            applyLayout(settings: model.settings)
            showSelectedPage(model.tabs.selectedID)
            showCommandBar(model.commandBar != nil)
            whatsNew.isHidden = model.whatsNew.isEmpty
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
        card.layer?.cornerRadius = visible ? Self.cornerRadius : 0
        card.layer?.borderWidth = visible ? 0.5 : 0
        onChromeChange?()
    }

    private func showSelectedPage(_ id: Tab.ID?) {
        let webView = id.map { model.page(for: $0).webView }
        guard webView !== hostedWebView else { return }
        hostedWebView?.removeFromSuperview()
        if let webView {
            embed(webView, in: card)
            if model.commandBar == nil { window?.makeFirstResponder(webView) }
        }
        hostedWebView = webView
        emptyState.isHidden = webView != nil
    }

    /// Hidden when closed so it never takes clicks meant for the page.
    private func showCommandBar(_ open: Bool) {
        guard commandBar.isHidden == open else { return }
        commandBar.isHidden = !open
        if !open, let webView = hostedWebView { window?.makeFirstResponder(webView) }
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

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            card.layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }
}

private struct EmptyPageView: View {
    var body: some View {
        Color(nsColor: .windowBackgroundColor)
    }
}
