import AppKit
import BrowserCore
import Observation
import SwiftUI
import WebEngine
import WebKit

/// Lays out sidebar and page. Pure AppKit so the web view is hosted directly, without SwiftUI in between.
@MainActor
final class BrowserLayoutView: NSView {
    static let sidebarWidth: CGFloat = 240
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
    private let emptyState: NSHostingView<EmptyPageView>
    /// A thin line on the page's top edge while it loads, shown with or without the sidebar.
    private let loadingBar: PassThroughHostingView<LoadingBar>
    private let commandBar: NSHostingView<CommandBarOverlay>
    /// The welcome tour, over everything else while it's open.
    private let onboarding: NSHostingView<OnboardingOverlay>
    /// The web view shown in each card, left to right.
    private var hostedWebViews: [NSView?] = [nil, nil]
    /// The tab shown in each card, so a click on a card can select it.
    private var shownTabs: [Tab.ID?] = [nil, nil]
    /// The page in each card, which tells its card's link preview what the pointer is on.
    private var hostedPages: [PageController?] = [nil, nil]
    /// The address of the link under the pointer, at the bottom of each card.
    private let linkPreviews = [LinkPreviewLabel(), LinkPreviewLabel()]
    /// Each web view's top constraint, which the find bar moves down.
    private var webViewTops: [NSLayoutConstraint?] = [nil, nil]
    /// Each web view's sides and bottom: pinned to its card, or a device's size in responsive design mode.
    private var webViewFits: [[NSLayoutConstraint]] = [[], []]
    private var shownViewports: [ResponsiveViewport?] = [nil, nil]
    /// ⌘F: the system find bar for the focused page.
    let findBar = FindBar()
    private var clickMonitor: Any?
    /// Two fingers sideways over the sidebar switch profiles.
    private let profileSwipe: ProfileSwipe
    private var scrollMonitor: Any?
    /// The scroll gesture in progress started over the sidebar.
    private var scrollingSidebar = false
    private let downloadsPanel: NSHostingView<DownloadsPanel>
    /// Over the page while a screenshot is being picked.
    private let screenshotOverlay: ScreenshotOverlay
    private let releaseNotesPanel: NSHostingView<ReleaseNotesOverlay>
    /// Over everything, never taking a click.
    private let confetti = ConfettiView()
    private var shownCelebrations = 0
    /// A short confirmation over the page, like "Copied". Never takes clicks.
    private let toast: ToastHostingView
    /// A feature's card over the page, like an on-device AI answer. Only the card takes clicks.
    private let featureCardHost: FeatureCardHostingView
    private var cardHideTask: Task<Void, Never>?
    private var layoutConstraints: [NSLayoutConstraint] = []
    private var commandBarOpen = false
    private var onboardingOpen = false

    init(model: BrowserModel, chrome: WindowChrome) {
        self.model = model
        self.chrome = chrome
        let swipe = ProfileSwipe()
        profileSwipe = swipe
        sidebar = NSHostingView(rootView: SidebarView(model: model, chrome: chrome, swipe: swipe))
        commandBar = NSHostingView(rootView: CommandBarOverlay(model: model))
        onboarding = NSHostingView(rootView: OnboardingOverlay(model: model))
        downloadsPanel = NSHostingView(rootView: DownloadsPanel(model: model))
        screenshotOverlay = ScreenshotOverlay(model: model)
        releaseNotesPanel = NSHostingView(rootView: ReleaseNotesOverlay(model: model))
        toast = ToastHostingView(rootView: ToastView(model: model))
        emptyState = NSHostingView(rootView: EmptyPageView(model: model))
        loadingBar = PassThroughHostingView(rootView: LoadingBar(model: model))
        let cardHost = FeatureCardHostingView(rootView: FeatureCardOverlay(model: model, onFrame: { _ in }))
        featureCardHost = cardHost
        super.init(frame: .zero)
        screenshotOverlay.target = { [weak self] in self?.focusedWebView }
        screenshotOverlay.isHidden = true
        cardHost.rootView = FeatureCardOverlay(model: model) { [weak cardHost] frame in cardHost?.cardFrame = frame }
        cardHost.sizingOptions = []
        cardHost.isHidden = true

        background.material = .sidebar
        background.blendingMode = .behindWindow
        background.state = .followsWindowActiveState

        card.onResize = { [weak model] fraction in model?.resizeSplit(to: fraction) }

        sidebar.sizingOptions = []
        // The sidebar starts at the very top, its first row beside the window buttons, not below a title bar.
        sidebar.safeAreaRegions = []
        commandBar.sizingOptions = []
        commandBar.isHidden = true
        onboarding.sizingOptions = []
        onboarding.safeAreaRegions = []
        onboarding.isHidden = true
        releaseNotesPanel.sizingOptions = []
        releaseNotesPanel.isHidden = true
        peekBackground.material = .sidebar
        peekBackground.blendingMode = .withinWindow
        peekBackground.state = .followsWindowActiveState
        peekBackground.wantsLayer = true
        peekBackground.layer?.cornerRadius = CornerRadius.card
        peekBackground.layer?.cornerCurve = .continuous
        peekBackground.layer?.masksToBounds = true
        peekBackground.layer?.borderWidth = 0.5
        peekBackground.alphaValue = 0
        updateColors()

        // The sidebar is above the page so it can float over it when it peeks.
        for view in [background, card, screenshotOverlay, loadingBar, featureCardHost, peekBackground, sidebar, downloadsPanel, toast, releaseNotesPanel, commandBar, confetti, onboarding] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        embed(emptyState, in: card.cards[0])
        fill(emptyState, in: card.cards[0])
        for (preview, container) in zip(linkPreviews, card.cards) { preview.place(in: container) }

        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),
            sidebar.topAnchor.constraint(equalTo: topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: Self.sidebarWidth),
            peekBackground.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 4),
            peekBackground.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -4),
            peekBackground.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 4),
            peekBackground.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -4),
            commandBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            commandBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            commandBar.topAnchor.constraint(equalTo: topAnchor),
            commandBar.bottomAnchor.constraint(equalTo: bottomAnchor),
            onboarding.leadingAnchor.constraint(equalTo: leadingAnchor),
            onboarding.trailingAnchor.constraint(equalTo: trailingAnchor),
            onboarding.topAnchor.constraint(equalTo: topAnchor),
            onboarding.bottomAnchor.constraint(equalTo: bottomAnchor),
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
            screenshotOverlay.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            screenshotOverlay.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            screenshotOverlay.topAnchor.constraint(equalTo: card.topAnchor),
            screenshotOverlay.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            loadingBar.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            loadingBar.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            loadingBar.topAnchor.constraint(equalTo: card.topAnchor),
            loadingBar.heightAnchor.constraint(equalToConstant: LoadingBar.height),
            // A strip down the page's side, as wide as the card and its glow. Hidden without a card.
            featureCardHost.widthAnchor.constraint(equalToConstant: FeatureCardView.width + 48),
            featureCardHost.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            featureCardHost.topAnchor.constraint(equalTo: card.topAnchor),
            featureCardHost.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            toast.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            toast.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
        ])
        track()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    /// Layer colors are fixed when set: read them again in Light, Dark and Increase Contrast.
    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            peekBackground.layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    /// Re-runs `apply` every time a model property it reads changes.
    private func track() {
        withObservationTracking {
            applyLayout(settings: model.settings)
            showPages(model.tabs)
            applySwipe(model.settings.swipesBetweenPages)
            showCommandBar(model.commandBar != nil)
            showOnboarding(model.onboarding != nil)
            downloadsPanel.isHidden = !model.isShowingDownloads
            showScreenshotPicker(model.screenshotPicker)
            showFeatureCard(model.featureCard != nil)
            focusCardIfComposing(model.featureCard?.phase == .composing)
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
        // The window buttons move into the sidebar on either side, so no strip above the page.
        let top = inset

        var constraints = [
            card.topAnchor.constraint(equalTo: topAnchor, constant: top),
            card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
        ]
        if leading {
            constraints += [
                sidebar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: shown ? 0 : -Self.sidebarWidth),
                card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: visible ? Self.sidebarWidth : 0),
                card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            ]
        } else {
            constraints += [
                sidebar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: shown ? 0 : Self.sidebarWidth),
                card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: visible ? -Self.sidebarWidth : 0),
                card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            ]
        }
        layoutConstraints = constraints
        NSLayoutConstraint.activate(constraints)

        // Off screen, the sidebar is hidden too, so VoiceOver and the Tab key don't land in it.
        if shown { sidebar.isHidden = false }
        if window != nil {
            NSAnimationContext.runAnimationGroup { context in
                // Reduce Motion: the sidebar appears in place, the peek background still fades.
                context.duration = Motion.appKitDuration
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
                context.allowsImplicitAnimation = true
                layoutSubtreeIfNeeded()
                peekBackground.animator().alphaValue = peeking ? 1 : 0
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !(self.model.settings.isSidebarVisible || self.chrome.isSidebarPeeking) else { return }
                    self.sidebar.isHidden = true
                }
            }
        } else {
            peekBackground.alphaValue = peeking ? 1 : 0
            sidebar.isHidden = !shown
        }
        card.roundsSingleCard = visible
        onChromeChange?()
    }

    /// Shows the selected tab, and the tab beside it when the selected tab is in a split.
    private func showPages(_ tabs: TabList) {
        let split = tabs.visibleSplit
        let ids: [Tab.ID?] = split.map { [$0.leading, $0.trailing] } ?? [tabs.selectedID, nil]
        let pages = ids.map { id in id.map { model.page(for: $0) } }
        let webViews = pages.map { $0?.webView as NSView? }
        for (index, webView) in webViews.enumerated() where webView !== hostedWebViews[index] {
            // The size constraints of responsive design mode belong to the web view: they go too.
            NSLayoutConstraint.deactivate(webViewFits[index])
            hostedWebViews[index]?.layer?.borderWidth = 0
            if let old = hostedWebViews[index], old.superview === card.cards[index] { old.removeFromSuperview() }
            webViewTops[index] = webView.map { embed($0, in: card.cards[index]) }
            hostedWebViews[index] = webView
            shownViewports[index] = nil
            webViewFits[index] = webView.map { fill($0, in: card.cards[index]) } ?? []
        }
        for index in ids.indices {
            let viewport = ids[index].flatMap { model.responsiveViewports[$0] }
            fit(index, to: viewport)
            if let page = pages[index] { model.applyResponsiveUserAgent(to: page, viewport: viewport) }
        }
        showLinkPreviews(for: pages)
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

    /// With the sidebar hidden, pushing the pointer to its edge shows it over the page, like Arc.
    /// It goes away once the pointer moves well past it.
    private func peekIfAtEdge(_ event: NSEvent) {
        guard event.window === window, !model.settings.isSidebarVisible, model.commandBar == nil else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let fromEdge = model.settings.sidebarPosition == .leading ? x : bounds.width - x
        if !chrome.isSidebarPeeking, fromEdge <= 4 {
            setSidebarPeeking(true)
        } else if chrome.isSidebarPeeking, fromEdge > Self.sidebarWidth + 24 {
            setSidebarPeeking(false)
        }
    }

    func setSidebarPeeking(_ peeking: Bool) {
        guard chrome.isSidebarPeeking != peeking, !model.settings.isSidebarVisible || !peeking else { return }
        chrome.isSidebarPeeking = peeking
        applyLayout(settings: model.settings)
    }

    private func selectCard(under event: NSEvent) {
        guard event.window === window, card.isSplit, model.commandBar == nil, model.screenshotPicker == nil,
              let index = card.card(at: event.locationInWindow), index != card.focusedCard,
              let id = shownTabs[index] else { return }
        model.select(id)
    }

    /// The screenshot picker covers the page and takes the keyboard, for Esc, while it's open.
    private func showScreenshotPicker(_ mode: ScreenshotMode?) {
        let wasOpen = screenshotOverlay.mode != nil
        screenshotOverlay.mode = mode
        screenshotOverlay.isHidden = mode == nil
        if mode != nil, !wasOpen {
            window?.makeFirstResponder(screenshotOverlay)
        } else if mode == nil, wasOpen, model.commandBar == nil, let webView = focusedWebView {
            window?.makeFirstResponder(webView)
        }
    }

    /// Shown with a card, hidden a moment after it goes, once its closing animation has played.
    private func showFeatureCard(_ shown: Bool) {
        cardHideTask?.cancel()
        if shown {
            featureCardHost.isHidden = false
        } else if !featureCardHost.isHidden {
            cardHideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                guard let self, !Task.isCancelled, self.model.featureCard == nil else { return }
                self.featureCardHost.isHidden = true
            }
        }
    }

    /// A card waiting for a question takes the keyboard from the page, so typing goes to its field.
    private func focusCardIfComposing(_ composing: Bool) {
        guard composing, model.commandBar == nil else { return }
        window?.makeFirstResponder(featureCardHost)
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
    /// The overlay stays on screen a moment after closing, so the bar can animate away.
    private func showCommandBar(_ open: Bool) {
        guard commandBarOpen != open else { return }
        commandBarOpen = open
        if open {
            commandBar.isHidden = false
            // Take the keyboard from the page, so the search field can have it as soon as it appears.
            window?.makeFirstResponder(commandBar)
        } else {
            if let webView = focusedWebView { window?.makeFirstResponder(webView) }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Motion.reducesMotion ? 150 : 300))
                guard let self, !self.commandBarOpen else { return }
                self.commandBar.isHidden = true
            }
        }
    }

    /// Like the command bar: on screen at once, hidden only after it has faded away.
    private func showOnboarding(_ open: Bool) {
        guard onboardingOpen != open else { return }
        onboardingOpen = open
        if open {
            onboarding.isHidden = false
            window?.makeFirstResponder(onboarding)
        } else {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Motion.reducesMotion ? 150 : 350))
                guard let self, !self.onboardingOpen else { return }
                self.onboarding.isHidden = true
            }
        }
    }

    /// Each card's page reports the link under the pointer to that card's preview.
    private func showLinkPreviews(for pages: [PageController?]) {
        for (index, page) in pages.enumerated() where page !== hostedPages[index] {
            hostedPages[index]?.onLinkHover = nil
            linkPreviews[index].reset()
            page?.onLinkHover = { [weak preview = linkPreviews[index]] url in preview?.hover(url) }
            hostedPages[index] = page
        }
    }

    /// Adds the view to the container, pinned to its top; `fill` or `fit` place the rest. Answers the top constraint.
    @discardableResult
    private func embed(_ view: NSView, in container: NSView) -> NSLayoutConstraint {
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view, positioned: .below, relativeTo: nil)
        let top = view.topAnchor.constraint(equalTo: container.topAnchor)
        top.isActive = true
        return top
    }

    /// The web view fills its card, except for the top the find bar moves.
    @discardableResult
    private func fill(_ view: NSView, in container: NSView) -> [NSLayoutConstraint] {
        let constraints = [
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ]
        NSLayoutConstraint.activate(constraints)
        return constraints
    }

    /// Responsive design mode: the web view at the device's size, centered at the top of its card,
    /// never bigger than the card (the page scrolls inside). nil fills the card again.
    private func fit(_ index: Int, to viewport: ResponsiveViewport?) {
        guard viewport != shownViewports[index], let view = hostedWebViews[index] else { return }
        let container = card.cards[index]
        NSLayoutConstraint.deactivate(webViewFits[index])
        shownViewports[index] = viewport
        view.wantsLayer = true
        view.layer?.borderWidth = viewport == nil ? 0 : 1
        view.layer?.borderColor = NSColor.separatorColor.cgColor
        guard let viewport else {
            webViewFits[index] = fill(view, in: container)
            return
        }
        let width = view.widthAnchor.constraint(equalToConstant: CGFloat(viewport.width))
        let height = view.heightAnchor.constraint(equalToConstant: CGFloat(viewport.height))
        width.priority = .defaultHigh
        height.priority = .defaultHigh
        webViewFits[index] = [
            width, height,
            view.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            view.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor),
            view.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor),
        ]
        NSLayoutConstraint.activate(webViewFits[index])
    }

}

/// The page card with no tab in it: what to do next, quietly.
struct EmptyPageView: View {
    let model: BrowserModel

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            // The command bar opens over this on its own; say nothing twice.
            if model.commandBar == nil {
                ContentUnavailableView {
                    Label("No Open Tabs", systemImage: "square.on.square.dashed")
                } description: {
                    if let keys = model.shortcutSymbols(for: .tabsNew) {
                        Text("Press \(keys) to open a page, search, or run any command.")
                    } else {
                        Text("Open a page, search, or run any command from the command bar.")
                    }
                } actions: {
                    Button("New Tab") { model.perform(CommandInvocation(.tabsNew)) }
                        .buttonStyle(.borderedProminent)
                }
                .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: model.commandBar == nil)
    }
}
