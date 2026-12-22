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

    let model: BrowserModel
    let chrome: WindowChrome
    /// This window's own state: which profile it shows (AR-08).
    let windowState: WindowState
    private let background = NSVisualEffectView()
    /// Behind the sidebar while it floats over the page.
    let peekBackground = NSVisualEffectView()
    /// The peeking sidebar's shadow, under the background, which clips to its corners.
    let peekShadow = PeekShadowView()
    /// Watches the pointer for the window's edge, only while the sidebar is hidden.
    var moveMonitor: Any?
    /// Tells `chrome` whether the window can be seen.
    var occlusionObserver: (any NSObjectProtocol)?
    private var keyMonitor: Any?
    /// Waits a moment with the pointer at the edge before the sidebar peeks.
    var peekTimer: Task<Void, Never>?
    /// Notices the pointer leaving the window, which ends a peek.
    private var windowTracking: NSTrackingArea?
    let sidebar: NSHostingView<SidebarView>
    /// The page, or two to four pages in a split view.
    let card = PageArea()
    private let emptyState: NSHostingView<EmptyPageView>
    /// A thin line on the page's top edge while it loads, shown with or without the sidebar.
    private let loadingBar: PassThroughHostingView<LoadingBar>
    /// With the sidebar hidden, the site and its lock at the page's top edge for a moment.
    private let siteChip: SiteChipHostingView
    let commandBar: NSHostingView<CommandBarOverlay>
    /// The welcome tour, over everything else while it's open.
    let onboarding: NSHostingView<OnboardingOverlay>
    /// Over everything while the profile or private window is locked (`ProfileLock`).
    let lockCover: NSHostingView<LockCover>
    /// The web view shown in each card, left to right.
    private var hostedWebViews = [NSView?](repeating: nil, count: TabSplit.maxTabs)
    /// Static copies of tabs that slept, over their cards until the live page is wanted.
    private let sleepingCopies = SleepingCopyOverlays()
    /// The tab shown in each card, so a click on a card can select it.
    private var shownTabs = [Tab.ID?](repeating: nil, count: TabSplit.maxTabs)
    /// The widths the last drag of a gap gave the split: showing them follows the pointer, no slide.
    private var draggedWidths: [Double]?
    /// The page in each card, which tells its card's link preview what the pointer is on.
    private var hostedPages = [PageController?](repeating: nil, count: TabSplit.maxTabs)
    /// The address of the link under the pointer, at the bottom of each card.
    private let linkPreviews = (0..<TabSplit.maxTabs).map { _ in LinkPreviewLabel() }
    private let splitPages: SplitPages
    /// Each web view's top constraint, which the find bar moves down.
    private var webViewTops = [NSLayoutConstraint?](repeating: nil, count: TabSplit.maxTabs)
    /// Each web view's sides and bottom: pinned to its card, or a device's size in responsive design mode.
    private var webViewFits = [[NSLayoutConstraint]](repeating: [], count: TabSplit.maxTabs)
    private var shownViewports = [ResponsiveViewport?](repeating: nil, count: TabSplit.maxTabs)
    /// The tab being dragged from the sidebar over the page's edge, and where in the split it would go.
    private var pageDrop: (tab: Tab.ID, index: Int)?
    /// ⌘F: the system find bar for the focused page.
    let findBar = FindBar()
    private var clickMonitor: Any?
    /// Two fingers sideways over the sidebar switch profiles.
    let profileSwipe: ProfileSwipe
    private var scrollMonitor: Any?
    /// The sidebar's edge, which you drag to resize it.
    let edgeHandle = SidebarEdgeHandle()
    var sidebarWidthConstraint: NSLayoutConstraint?
    /// The width while the edge is being dragged; saved to Settings on release.
    var liveWidth: CGFloat?
    /// Dragged on past the icons: the sidebar hides when the drag ends.
    var hidesOnRelease = false
    /// The sidebar's width now: while dragging, folded to icons, or as saved.
    var sidebarWidth: CGFloat {
        liveWidth ?? CGFloat(model.settings.sidebarShowsIcons ? SidebarEdgeDrag.iconsWidth : model.settings.sidebarWidth)
    }
    /// The scroll gesture in progress started over the sidebar.
    var scrollingSidebar = false
    let downloadsPanel: NSHostingView<DownloadsPanel>
    /// Over the page while a screenshot is being picked.
    let screenshotOverlay: ScreenshotOverlay
    let releaseNotesPanel: NSHostingView<ReleaseNotesOverlay>
    /// Over everything, never taking a click.
    let confetti = ConfettiView()
    /// Celebrations this window has played or let pass: a window opened after one doesn't play it.
    var shownCelebrations = 0
    /// A short confirmation over the page, like "Copied". Never takes clicks.
    private let toast: ToastHostingView
    /// A feature's card over the page, like an on-device AI answer. Only the card takes clicks.
    let featureCardHost: FeatureCardHostingView
    var cardHideTask: Task<Void, Never>?
    /// ⌃Tab's list of recent tabs, in the middle of the page. Never takes clicks.
    private let recentTabs: PassThroughHostingView<RecentTabsOverlay>
    var layoutConstraints: [NSLayoutConstraint] = []
    /// The layout a sidebar fading out with Reduce Motion takes once it's gone; see `fadeSidebar`.
    var pendingFadeConstraints: [NSLayoutConstraint] = []
    var commandBarOpen = false
    var downloadsOpen = false
    /// While Downloads is open, the toast shows below it, so neither covers the other.
    lazy var toastBelowDownloads = toast.topAnchor.constraint(greaterThanOrEqualTo: downloadsPanel.bottomAnchor)
    var onboardingOpen = false
    private lazy var permissionPopover = PermissionPopover(model: model)
    /// A point on the page's top edge for the permission popover while the full sidebar is hidden.
    private let promptAnchor = PopoverAnchorView()

    /// - Parameter playsLaunchConfetti: a window Koru opens at launch plays the confetti of the
    ///   update that launch celebrates; one opened later doesn't.
    init(model: BrowserModel, chrome: WindowChrome, windowState: WindowState, playsLaunchConfetti: Bool = false) {
        shownCelebrations = playsLaunchConfetti ? 0 : model.celebrations
        self.model = model
        self.chrome = chrome
        self.windowState = windowState
        splitPages = SplitPages(model: model)
        let swipe = ProfileSwipe()
        profileSwipe = swipe
        sidebar = NSHostingView(rootView: SidebarView(model: model, chrome: chrome, swipe: swipe, window: windowState))
        commandBar = NSHostingView(rootView: CommandBarOverlay(model: model))
        onboarding = NSHostingView(rootView: OnboardingOverlay(model: model))
        lockCover = NSHostingView(rootView: LockCover(model: model, window: windowState))
        downloadsPanel = NSHostingView(rootView: DownloadsPanel(model: model))
        screenshotOverlay = ScreenshotOverlay(model: model)
        releaseNotesPanel = NSHostingView(rootView: ReleaseNotesOverlay(model: model))
        toast = ToastHostingView(rootView: ToastView(model: model))
        emptyState = NSHostingView(rootView: EmptyPageView(model: model, window: windowState))
        loadingBar = PassThroughHostingView(rootView: LoadingBar(model: model, window: windowState))
        siteChip = SiteChipHostingView(rootView: SiteChipView(model: model, window: windowState, presence: SiteChipPresence(), isFullScreenVideo: { false }))
        let cardHost = FeatureCardHostingView(rootView: FeatureCardOverlay(model: model, onFrame: { _ in }))
        featureCardHost = cardHost
        recentTabs = PassThroughHostingView(rootView: RecentTabsOverlay(model: model))
        super.init(frame: .zero)
        screenshotOverlay.target = { [weak self] in self?.focusedWebView }
        siteChip.rootView = SiteChipView(model: model, window: windowState, presence: siteChip.rootView.presence) { [weak self] in
            self?.isPlayingFullScreenVideo ?? false
        }
        screenshotOverlay.isHidden = true
        cardHost.rootView = FeatureCardOverlay(model: model) { [weak cardHost] frame in cardHost?.cardFrame = frame }
        cardHost.sizingOptions = []
        cardHost.isHidden = true

        background.material = .sidebar
        background.blendingMode = .behindWindow
        background.state = .followsWindowActiveState

        card.onResize = { [weak self, weak model] divider, position in
            guard let self, let model else { return }
            // A tick on Force Touch trackpads as the two cards beside the gap reach the same width.
            let balanced = model.tabs.visibleSplit?.reachesBalance(movingDivider: divider, to: position) == true
            model.session.editTabs { $0.resizeSplit(divider: divider, to: position) }
            self.draggedWidths = model.tabs.visibleSplit?.widths
            if balanced { Haptics.tap(.alignment) }
        }
        card.onEqualize = { [weak model] in model?.session.editTabs { $0.equalizeSplit() } }
        chrome.trackPageDrop = { [weak self] id, point in self?.trackPageDrop(id, at: point) ?? false }
        chrome.finishPageDrop = { [weak self] id in self?.finishPageDrop(id) ?? false }

        sidebar.sizingOptions = []
        // The sidebar starts at the very top, its first row beside the window buttons, not below a title bar.
        sidebar.safeAreaRegions = []
        commandBar.sizingOptions = []
        commandBar.isHidden = true
        onboarding.sizingOptions = []
        onboarding.safeAreaRegions = []
        onboarding.isHidden = true
        lockCover.sizingOptions = []
        lockCover.safeAreaRegions = []
        lockCover.isHidden = true
        // The line belongs on the page's top edge. With the title bar's safe area it drew about
        // 28 points down, across the page's own header.
        loadingBar.safeAreaRegions = []
        releaseNotesPanel.sizingOptions = []
        releaseNotesPanel.isHidden = true
        downloadsPanel.isHidden = true
        peekBackground.material = .sidebar
        peekBackground.blendingMode = .withinWindow
        peekBackground.state = .followsWindowActiveState
        peekBackground.wantsLayer = true
        peekBackground.layer?.cornerRadius = CornerRadius.card
        peekBackground.layer?.cornerCurve = .continuous
        peekBackground.layer?.masksToBounds = true
        peekBackground.layer?.borderWidth = 0.5
        peekBackground.alphaValue = 0
        peekShadow.alphaValue = 0
        updateColors()

        // The sidebar is above the page so it can float over it when it peeks.
        for view in [background, card, promptAnchor, screenshotOverlay, loadingBar, siteChip, featureCardHost, peekShadow, peekBackground, sidebar, edgeHandle, downloadsPanel, toast, recentTabs, releaseNotesPanel, commandBar, confetti, onboarding, lockCover] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        embed(emptyState, in: card.cards[0])
        fill(emptyState, in: card.cards[0])
        for (preview, container) in zip(linkPreviews, card.cards) { preview.place(in: container) }

        NSLayoutConstraint.activate([
            promptAnchor.topAnchor.constraint(equalTo: card.topAnchor),
            promptAnchor.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            promptAnchor.widthAnchor.constraint(equalToConstant: 2),
            promptAnchor.heightAnchor.constraint(equalToConstant: 1),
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
            peekShadow.leadingAnchor.constraint(equalTo: peekBackground.leadingAnchor),
            peekShadow.trailingAnchor.constraint(equalTo: peekBackground.trailingAnchor),
            peekShadow.topAnchor.constraint(equalTo: peekBackground.topAnchor),
            peekShadow.bottomAnchor.constraint(equalTo: peekBackground.bottomAnchor),
            commandBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            commandBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            commandBar.topAnchor.constraint(equalTo: topAnchor),
            commandBar.bottomAnchor.constraint(equalTo: bottomAnchor),
            onboarding.leadingAnchor.constraint(equalTo: leadingAnchor),
            onboarding.trailingAnchor.constraint(equalTo: trailingAnchor),
            onboarding.topAnchor.constraint(equalTo: topAnchor),
            onboarding.bottomAnchor.constraint(equalTo: bottomAnchor),
            lockCover.leadingAnchor.constraint(equalTo: leadingAnchor),
            lockCover.trailingAnchor.constraint(equalTo: trailingAnchor),
            lockCover.topAnchor.constraint(equalTo: topAnchor),
            lockCover.bottomAnchor.constraint(equalTo: bottomAnchor),
            releaseNotesPanel.leadingAnchor.constraint(equalTo: leadingAnchor),
            releaseNotesPanel.trailingAnchor.constraint(equalTo: trailingAnchor),
            releaseNotesPanel.topAnchor.constraint(equalTo: topAnchor),
            releaseNotesPanel.bottomAnchor.constraint(equalTo: bottomAnchor),
            confetti.leadingAnchor.constraint(equalTo: leadingAnchor),
            confetti.trailingAnchor.constraint(equalTo: trailingAnchor),
            confetti.topAnchor.constraint(equalTo: topAnchor),
            confetti.bottomAnchor.constraint(equalTo: bottomAnchor),
            // Downloads in the top corner, where Safari puts them.
            // The panel's view has 4 points of room around the card for its shadow as it moves.
            downloadsPanel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            downloadsPanel.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            screenshotOverlay.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            screenshotOverlay.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            screenshotOverlay.topAnchor.constraint(equalTo: card.topAnchor),
            screenshotOverlay.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            loadingBar.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            loadingBar.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            loadingBar.topAnchor.constraint(equalTo: card.topAnchor),
            loadingBar.heightAnchor.constraint(equalToConstant: LoadingBar.height),
            siteChip.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            siteChip.topAnchor.constraint(equalTo: card.topAnchor, constant: 4),
            // A strip down the page's side, as wide as the card and its glow. Hidden without a card.
            featureCardHost.widthAnchor.constraint(equalToConstant: FeatureCardView.width + 48),
            featureCardHost.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            featureCardHost.topAnchor.constraint(equalTo: card.topAnchor),
            featureCardHost.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            toast.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            toast.topAnchor.constraint(greaterThanOrEqualTo: card.topAnchor, constant: 14),
            {
                let atTop = toast.topAnchor.constraint(equalTo: card.topAnchor, constant: 14)
                atTop.priority = .defaultHigh
                return atTop
            }(),
            recentTabs.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            recentTabs.centerYAnchor.constraint(equalTo: card.centerYAnchor),
        ])
        let widthConstraint = sidebar.widthAnchor.constraint(equalToConstant: Self.defaultSidebarWidth)
        widthConstraint.isActive = true
        sidebarWidthConstraint = widthConstraint
        edgeHandle.onDrag = { [weak self] width in self?.dragEdge(to: width) }
        edgeHandle.onEnd = { [weak self] in self?.endEdgeDrag() }
        edgeHandle.onReset = { [weak self] in self?.model.perform(CommandInvocation(.sidebarSetWidth)) }
        chrome.addressAnchorMoved = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                showPermissionPrompt(here: model.isFront(windowState))
            }
        }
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

    /// Re-runs each part every time a model property it reads changes. The window layout is
    /// tracked on its own, so a tab or page change never redoes its constraints and its animation,
    /// and a layout change never shows the pages again (AR-05).
    private func track() {
        trackLayout()
        trackContent()
    }

    private func trackLayout() {
        withObservationTracking {
            applyLayout(settings: model.settings)
        } onChange: {
            Task { @MainActor [weak self] in self?.trackLayout() }
        }
    }

    /// The pages on screen and everything over them.
    private func trackContent() {
        withObservationTracking {
            showPages(model.content(of: windowState))
            applySwipe(model.settings.swipesBetweenPages)
            // What sits over the page belongs to the window in front, where commands act (AR-08).
            let front = model.isFront(windowState)
            showCommandBar(front && model.commandBar != nil)
            showOnboarding(front && model.onboarding != nil)
            showLockCover(model.isLocked(in: windowState))
            keepKeyboardOnLockCover(model.isLocked(in: windowState))
            showDownloads(front && model.isShowingDownloads)
            showScreenshotPicker(front ? model.screenshotPicker : nil)
            showFeatureCard(front && model.featureCard != nil)
            focusCardIfComposing(front && model.featureCard?.phase == .composing)
            showReleaseNotes(front && model.isReleaseNotesShown)
            celebrate(model.celebrations)
            toast.isHidden = !front
            recentTabs.isHidden = !front
            showPermissionPrompt(here: front)
        } onChange: {
            Task { @MainActor [weak self] in self?.trackContent() }
        }
    }

    /// The tab's permission question: by the address pill, or hanging from the page's top edge
    /// when the full sidebar isn't showing.
    private func showPermissionPrompt(here front: Bool) {
        // The popover floats above the lock cover: a locked window asks nothing, and names no site (PLK-1).
        guard front, !model.isLocked else { return permissionPopover.close() }
        let settings = model.settings
        if settings.isSidebarVisible, !settings.sidebarShowsIcons, let pill = chrome.addressAnchor, pill.window != nil {
            let edge: NSRectEdge = sidebarSide == .left ? .maxX : .minX
            permissionPopover.show(model.permissionPrompt, at: .init(view: pill, rect: pill.bounds, edge: edge))
        } else {
            permissionPopover.show(model.permissionPrompt, at: .init(view: promptAnchor, rect: promptAnchor.bounds, edge: .minY))
        }
    }

    /// Shows the selected tab, and the tabs beside it when the selected tab is in a split.
    private func showPages(_ shown: WindowContent) {
        let tabs = shown.tabs
        let split = tabs.visibleSplit
        let wanted: [Tab.ID?] = split?.ids ?? [tabs.selectedID]
        // A page is on screen in one window: one the window in front shows stays there (AR-08).
        let onScreen = wanted.map { id in id.flatMap { shown.elsewhere.contains($0) ? nil : $0 } }
        let ids = onScreen + [Tab.ID?](repeating: nil, count: TabSplit.maxTabs - onScreen.count)
        let pages = ids.map { id in id.map { shown.page(for: $0) } }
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
        splitPages.show(pages, tabs: ids, syncsScroll: split?.syncsScroll == true)
        let selectionChanged = shownTabs[card.focusedCard] != tabs.selectedID
        // The same tabs with new widths that no drag asked for: a divider moved from the keyboard,
        // or evened out. Slide it. (A drag's last widths can arrive after the mouse is up.)
        let sameTabs = shownTabs == ids
        shownTabs = ids
        card.setSplitWidths(split?.widths, animated: sameTabs && split?.widths != draggedWidths)
        card.focusedCard = ids.firstIndex(of: tabs.selectedID) ?? 0
        card.developerCards = Set(ids.indices.filter { index in
            model.settings.developerMode && DeveloperMode.isLocalSite(ids[index].flatMap { tabs.tab($0)?.url })
        })
        emptyState.isHidden = webViews[0] != nil
        findBar.attach(focusedWebView as? WKWebView, in: card.cards[card.focusedCard], top: webViewTops[card.focusedCard])
        let locked = model.isLocked(in: windowState)
        if selectionChanged, model.commandBar == nil, !locked, let webView = hostedWebViews[card.focusedCard] {
            window?.makeFirstResponder(webView)
        }
        let keyboard = selectionChanged && model.commandBar == nil && !locked
        sleepingCopies.show(ids, in: card.cards, focused: keyboard ? card.focusedCard : nil, shown: shown)
    }

    var focusedWebView: NSView? { hostedWebViews[card.focusedCard] }

    /// A page on screen shows an element full screen, like a video: the site chip stays away.
    /// Every card, not just the focused one, so a tab switch the layout hasn't caught up with yet still counts.
    private var isPlayingFullScreenVideo: Bool {
        hostedWebViews.contains { ($0 as? WKWebView).map { $0.fullscreenState != .notInFullscreen } ?? false }
    }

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
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        watchPointerForPeek(false)
        watchOcclusion(of: newWindow)
        guard newWindow != nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.selectCard(under: event)
                self?.endPeek(clickingAt: event)
            }
            return event
        }
        // Esc puts a peeking sidebar away.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let swallowed = MainActor.assumeIsolated { self?.endPeek(escape: event) ?? false }
            return swallowed ? nil : event
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let swallowed = MainActor.assumeIsolated { self?.swipeSidebar(event) ?? false }
            return swallowed ? nil : event
        }
        newWindow?.acceptsMouseMovedEvents = true
        watchPointerForPeek(!model.settings.isSidebarVisible)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let windowTracking { removeTrackingArea(windowTracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        windowTracking = area
    }

    /// The pointer left the window: no peek, and none waiting to start.
    override func mouseExited(with event: NSEvent) {
        guard event.trackingArea === windowTracking else { return super.mouseExited(with: event) }
        setSidebarPeeking(false)
    }

    /// A tab dragged from the sidebar, at `point` in the sidebar's coordinates: whether it's over
    /// an edge of the page where it would join the split, which the page then shows.
    private func trackPageDrop(_ id: Tab.ID, at point: CGPoint) -> Bool {
        let shown = model.tabs.visibleIDs
        // Over the sidebar, even one peeking over the page, the drag belongs to the sidebar.
        let overPage = !sidebar.bounds.contains(point) || sidebar.isHidden
        let index = overPage ? card.dropIndex(at: card.convert(point, from: sidebar)) : nil
        guard let index, !shown.contains(id), shown.count < TabSplit.maxTabs, model.commandBar == nil else {
            pageDrop = nil
            card.showDropHint(at: nil)
            return false
        }
        if pageDrop?.index != index { Haptics.tap(pageDrop == nil ? .levelChange : .alignment) }
        pageDrop = (id, index)
        card.showDropHint(at: index)
        return true
    }

    /// The drag ended: adds the tab to the split where the page showed it would go.
    private func finishPageDrop(_ id: Tab.ID) -> Bool {
        defer { pageDrop = nil; card.showDropHint(at: nil) }
        guard let drop = pageDrop, drop.tab == id else { return false }
        model.perform(CommandInvocation(.splitAdd, ["id": .string(id.uuidString), "position": .integer(drop.index)]))
        return true
    }

    private func selectCard(under event: NSEvent) {
        guard event.window === window, card.isSplit, model.commandBar == nil, model.screenshotPicker == nil,
              let index = card.card(at: event.locationInWindow), index != card.focusedCard,
              let id = shownTabs[index] else { return }
        model.select(id)
    }

    /// Whether a view is part of the command bar, such as its search field while you type.
    func isInCommandBar(_ view: NSView) -> Bool { view.isDescendant(of: commandBar) }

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
