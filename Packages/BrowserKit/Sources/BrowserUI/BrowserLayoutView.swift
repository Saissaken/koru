import AppKit
import BrowserCore
import Observation
import SwiftUI
import WebEngine
import WebKit

/// Lays out sidebar and page. Pure AppKit so the web view is hosted directly, without SwiftUI in between.
@MainActor
final class BrowserLayoutView: NSView {
    /// The default width; the real one is `sidebarWidth`, which you can drag.
    static let defaultSidebarWidth = CGFloat(BrowserSettings.defaultSidebarWidth)
    static let cardInset: CGFloat = 8

    var onChromeChange: (() -> Void)?

    private let model: BrowserModel
    private let chrome: WindowChrome
    private let background = NSVisualEffectView()
    /// Behind the sidebar while it floats over the page.
    private let peekBackground = NSVisualEffectView()
    private var moveMonitor: Any?
    private let sidebar: NSHostingView<SidebarView>
    /// The page, or two pages in a split view.
    private let card = PageArea()
    private let emptyState = NSHostingView(rootView: EmptyPageView())
    private let commandBar: NSHostingView<CommandBarOverlay>
    /// The web view shown in each card, left to right.
    private var hostedWebViews: [NSView?] = [nil, nil]
    /// The tab shown in each card, so a click on a card can select it.
    private var shownTabs: [Tab.ID?] = [nil, nil]
    /// Each web view's top constraint, which the find bar moves down.
    private var webViewTops: [NSLayoutConstraint?] = [nil, nil]
    /// ⌘F: the system find bar for the focused page.
    let findBar = FindBar()
    private var clickMonitor: Any?
    /// Two fingers sideways over the sidebar switch profiles.
    private let profileSwipe: ProfileSwipe
    private var scrollMonitor: Any?
    /// The sidebar's edge, which you drag to resize it.
    private let edgeHandle = SidebarEdgeHandle()
    private var sidebarWidthConstraint: NSLayoutConstraint?
    /// The width while the edge is being dragged; saved to Settings on release.
    private var liveWidth: CGFloat?
    /// The sidebar's width now: while dragging, or as saved.
    var sidebarWidth: CGFloat { liveWidth ?? CGFloat(model.settings.sidebarWidth) }
    /// The scroll gesture in progress started over the sidebar.
    private var scrollingSidebar = false
    private let downloadsPanel: NSHostingView<DownloadsPanel>
    private let releaseNotesPanel: NSHostingView<ReleaseNotesOverlay>
    /// Over everything, never taking a click.
    private let confetti = ConfettiView()
    private var shownCelebrations = 0
    /// A short confirmation over the page, like "Copied". Never takes clicks.
    private let toast: ToastHostingView
    private var layoutConstraints: [NSLayoutConstraint] = []

    init(model: BrowserModel, chrome: WindowChrome) {
        self.model = model
        self.chrome = chrome
        let swipe = ProfileSwipe()
        profileSwipe = swipe
        sidebar = NSHostingView(rootView: SidebarView(model: model, chrome: chrome, swipe: swipe))
        commandBar = NSHostingView(rootView: CommandBarOverlay(model: model))
        downloadsPanel = NSHostingView(rootView: DownloadsPanel(model: model))
        releaseNotesPanel = NSHostingView(rootView: ReleaseNotesOverlay(model: model))
        toast = ToastHostingView(rootView: ToastView(model: model))
        super.init(frame: .zero)

        background.material = .sidebar
        background.blendingMode = .behindWindow
        background.state = .followsWindowActiveState

        card.onResize = { [weak model] fraction in model?.resizeSplit(to: fraction) }

        sidebar.sizingOptions = []
        // The sidebar starts at the very top, its first row beside the window buttons, not below a title bar.
        sidebar.safeAreaRegions = []
        commandBar.sizingOptions = []
        releaseNotesPanel.sizingOptions = []
        releaseNotesPanel.isHidden = true
        peekBackground.material = .sidebar
        peekBackground.blendingMode = .withinWindow
        peekBackground.state = .followsWindowActiveState
        peekBackground.wantsLayer = true
        peekBackground.layer?.cornerRadius = 10
        peekBackground.layer?.masksToBounds = true
        peekBackground.layer?.borderWidth = 0.5
        peekBackground.layer?.borderColor = NSColor.separatorColor.cgColor
        peekBackground.alphaValue = 0

        // The sidebar is above the page so it can float over it when it peeks.
        for view in [background, card, peekBackground, sidebar, edgeHandle, downloadsPanel, toast, releaseNotesPanel, commandBar, confetti] as [NSView] {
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
            edgeHandle.topAnchor.constraint(equalTo: topAnchor),
            edgeHandle.bottomAnchor.constraint(equalTo: bottomAnchor),
            edgeHandle.widthAnchor.constraint(equalToConstant: SidebarEdgeHandle.width),
            peekBackground.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 4),
            peekBackground.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -4),
            peekBackground.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 4),
            peekBackground.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -4),
            commandBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            commandBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            commandBar.topAnchor.constraint(equalTo: topAnchor),
            commandBar.bottomAnchor.constraint(equalTo: bottomAnchor),
            releaseNotesPanel.leadingAnchor.constraint(equalTo: leadingAnchor),
            releaseNotesPanel.trailingAnchor.constraint(equalTo: trailingAnchor),
            releaseNotesPanel.topAnchor.constraint(equalTo: topAnchor),
            releaseNotesPanel.bottomAnchor.constraint(equalTo: bottomAnchor),
            confetti.leadingAnchor.constraint(equalTo: leadingAnchor),
            confetti.trailingAnchor.constraint(equalTo: trailingAnchor),
            confetti.topAnchor.constraint(equalTo: topAnchor),
            confetti.bottomAnchor.constraint(equalTo: bottomAnchor),
            // Downloads in the top corner, where Safari puts them.
            downloadsPanel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            downloadsPanel.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            toast.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            toast.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
        ])
        let widthConstraint = sidebar.widthAnchor.constraint(equalToConstant: Self.defaultSidebarWidth)
        widthConstraint.isActive = true
        sidebarWidthConstraint = widthConstraint
        edgeHandle.onDrag = { [weak self] width in self?.dragEdge(to: width) }
        edgeHandle.onEnd = { [weak self] in self?.endEdgeDrag() }
        edgeHandle.onReset = { [weak self] in self?.model.perform(CommandInvocation(.sidebarSetWidth)) }
        track()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Re-runs `apply` every time a model property it reads changes.
    private func track() {
        withObservationTracking {
            applyLayout(settings: model.settings)
            showPages(model.tabs)
            applySwipe(model.settings.swipesBetweenPages)
            showCommandBar(model.commandBar != nil)
            downloadsPanel.isHidden = !model.isShowingDownloads
            showReleaseNotes(model.isReleaseNotesShown)
            celebrate(model.celebrations)
        } onChange: {
            Task { @MainActor [weak self] in self?.track() }
        }
    }

    private func applyLayout(settings: BrowserSettings) {
        NSLayoutConstraint.deactivate(layoutConstraints)
        let visible = settings.isSidebarVisible
        if visible, chrome.isSidebarPeeking { chrome.isSidebarPeeking = false }
        let peeking = chrome.isSidebarPeeking
        let shown = visible || peeking
        let inset = visible ? Self.cardInset : 0
        let leading = settings.sidebarPosition == .leading
        let width = sidebarWidth
        sidebarWidthConstraint?.constant = width
        profileSwipe.width = Double(width)
        edgeHandle.isHidden = !visible
        edgeHandle.leadingSide = leading
        // The window buttons move into the sidebar on either side, so no strip above the page.
        let top = inset

        var constraints = [
            card.topAnchor.constraint(equalTo: topAnchor, constant: top),
            card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
        ]
        // The handle sits mostly on the sidebar's side, so the page keeps its edge.
        let reach = SidebarEdgeHandle.width - SidebarEdgeHandle.overPage
        if leading {
            constraints += [
                sidebar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: shown ? 0 : -width),
                card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: visible ? width : 0),
                card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
                edgeHandle.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -reach),
            ]
        } else {
            constraints += [
                sidebar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: shown ? 0 : width),
                card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: visible ? -width : 0),
                card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
                edgeHandle.trailingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: reach),
            ]
        }
        layoutConstraints = constraints
        NSLayoutConstraint.activate(constraints)

        if window != nil, liveWidth == nil {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.allowsImplicitAnimation = true
                layoutSubtreeIfNeeded()
                peekBackground.animator().alphaValue = peeking ? 1 : 0
            }
        } else {
            peekBackground.alphaValue = peeking ? 1 : 0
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
            webViewTops[index] = webView.map { embed($0, in: card.cards[index]) }
            hostedWebViews[index] = webView
        }
        let selectionChanged = shownTabs[card.focusedCard] != tabs.selectedID
        shownTabs = ids
        card.splitFraction = split?.fraction
        card.focusedCard = ids.firstIndex(of: tabs.selectedID) ?? 0
        emptyState.isHidden = webViews[0] != nil
        findBar.attach(focusedWebView as? WKWebView, in: card.cards[card.focusedCard], top: webViewTops[card.focusedCard])
        if selectionChanged, model.commandBar == nil, let webView = hostedWebViews[card.focusedCard] {
            window?.makeFirstResponder(webView)
        }
    }

    private var focusedWebView: NSView? { hostedWebViews[card.focusedCard] }

    /// The two-finger swipe back and forward, on the pages on screen (and set again whenever they change).
    private func applySwipe(_ enabled: Bool) {
        for webView in hostedWebViews.compactMap({ $0 as? WKWebView }) where webView.allowsBackForwardNavigationGestures != enabled {
            webView.allowsBackForwardNavigationGestures = enabled
        }
    }

    /// Whether swipes are on for the page in front. For the smoke test.
    var swipesOnFocusedPage: Bool? { (focusedWebView as? WKWebView)?.allowsBackForwardNavigationGestures }

    /// A click on the other side of a split selects its tab. The click still reaches the page.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        guard newWindow != nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated { self?.selectCard(under: event) }
            return event
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let swallowed = MainActor.assumeIsolated { self?.swipeSidebar(event) ?? false }
            return swallowed ? nil : event
        }
        if let moveMonitor { NSEvent.removeMonitor(moveMonitor) }
        newWindow?.acceptsMouseMovedEvents = true
        moveMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            MainActor.assumeIsolated { self?.peekIfAtEdge(event) }
            return event
        }
    }

    /// Sends trackpad scrolls that start over the sidebar to the profile swipe. The whole gesture,
    /// momentum included, goes there, even if the pointer drifts onto the page.
    private func swipeSidebar(_ event: NSEvent) -> Bool {
        guard event.window === window else { return false }
        if event.phase == .began {
            let point = sidebar.convert(event.locationInWindow, from: nil)
            scrollingSidebar = !sidebar.isHidden && sidebar.bounds.contains(point) && model.commandBar == nil
        }
        return scrollingSidebar && profileSwipe.handle(event, model: model)
    }

    /// Follows the pointer while the sidebar's edge is dragged: the layout changes on this frame,
    /// with no animation, and nothing is saved until the drag ends.
    private func dragEdge(to proposed: CGFloat) {
        let range = BrowserSettings.sidebarWidths
        var width = min(max(proposed, CGFloat(range.lowerBound)), CGFloat(range.upperBound))
        // A light detent at the default width, so it's easy to go back to.
        let snapped = abs(width - Self.defaultSidebarWidth) <= 6
        if snapped { width = Self.defaultSidebarWidth }
        let wasSnapped = liveWidth == Self.defaultSidebarWidth
        let atLimit = width == CGFloat(range.lowerBound) || width == CGFloat(range.upperBound)
        if let liveWidth, (snapped && !wasSnapped) || (atLimit && liveWidth != width) { Haptics.tap(.alignment) }
        liveWidth = width.rounded()
        applyLayout(settings: model.settings)
    }

    private func endEdgeDrag() {
        guard let width = liveWidth else { return }
        liveWidth = nil
        model.perform(CommandInvocation(.sidebarSetWidth, ["width": .integer(Int(width))]))
        applyLayout(settings: model.settings)
    }

    /// With the sidebar hidden, pushing the pointer to its edge shows it over the page, like Arc.
    /// It goes away once the pointer moves well past it.
    private func peekIfAtEdge(_ event: NSEvent) {
        guard event.window === window, !model.settings.isSidebarVisible, model.commandBar == nil else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let fromEdge = model.settings.sidebarPosition == .leading ? x : bounds.width - x
        if !chrome.isSidebarPeeking, fromEdge <= 4 {
            setSidebarPeeking(true)
        } else if chrome.isSidebarPeeking, fromEdge > sidebarWidth + 24 {
            setSidebarPeeking(false)
        }
    }

    func setSidebarPeeking(_ peeking: Bool) {
        guard chrome.isSidebarPeeking != peeking, !model.settings.isSidebarVisible || !peeking else { return }
        chrome.isSidebarPeeking = peeking
        applyLayout(settings: model.settings)
    }

    private func selectCard(under event: NSEvent) {
        guard event.window === window, card.isSplit, model.commandBar == nil,
              let index = card.card(at: event.locationInWindow), index != card.focusedCard,
              let id = shownTabs[index] else { return }
        model.select(id)
    }

    private func showReleaseNotes(_ open: Bool) {
        guard releaseNotesPanel.isHidden == open else { return }
        releaseNotesPanel.isHidden = !open
        if open {
            // So Esc reaches the panel's close button, not the page.
            window?.makeFirstResponder(releaseNotesPanel)
        } else if let webView = focusedWebView {
            window?.makeFirstResponder(webView)
        }
    }

    private func celebrate(_ count: Int) {
        guard count > shownCelebrations else { return }
        shownCelebrations = count
        confetti.burst()
    }

    /// Hidden when closed so it never takes clicks meant for the page.
    private func showCommandBar(_ open: Bool) {
        guard commandBar.isHidden == open else { return }
        commandBar.isHidden = !open
        if open {
            // Take the keyboard from the page, so the search field can have it as soon as it appears.
            window?.makeFirstResponder(commandBar)
        } else if let webView = focusedWebView {
            window?.makeFirstResponder(webView)
        }
    }

    /// Fills the container with the view. Answers the top constraint.
    @discardableResult
    private func embed(_ view: NSView, in container: NSView) -> NSLayoutConstraint {
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view, positioned: .below, relativeTo: nil)
        let top = view.topAnchor.constraint(equalTo: container.topAnchor)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            top,
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return top
    }

}

private struct EmptyPageView: View {
    var body: some View {
        Color(nsColor: .windowBackgroundColor)
    }
}
