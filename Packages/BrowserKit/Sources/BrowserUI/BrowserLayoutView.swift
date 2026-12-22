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
    /// This window's own state: which profile it shows (AR-08).
    let windowState: WindowState
    private let background = NSVisualEffectView()
    /// Behind the sidebar while it floats over the page.
    private let peekBackground = NSVisualEffectView()
    /// The peeking sidebar's shadow, under the background, which clips to its corners.
    private let peekShadow = PeekShadowView()
    private var moveMonitor: Any?
    private var keyMonitor: Any?
    /// Waits a moment with the pointer at the edge before the sidebar peeks.
    private var peekTimer: Task<Void, Never>?
    /// Notices the pointer leaving the window, which ends a peek.
    private var windowTracking: NSTrackingArea?
    private let sidebar: NSHostingView<SidebarView>
    /// The page, or two to four pages in a split view.
    private let card = PageArea()
    private let emptyState: NSHostingView<EmptyPageView>
    /// A thin line on the page's top edge while it loads, shown with or without the sidebar.
    private let loadingBar: PassThroughHostingView<LoadingBar>
    /// With the sidebar hidden, the site and its lock at the page's top edge for a moment.
    private let siteChip: SiteChipHostingView
    private let commandBar: NSHostingView<CommandBarOverlay>
    /// The welcome tour, over everything else while it's open.
    private let onboarding: NSHostingView<OnboardingOverlay>
    /// Over everything while the profile or private window is locked (`ProfileLock`).
    private let lockCover: NSHostingView<LockCover>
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
    private let profileSwipe: ProfileSwipe
    private var scrollMonitor: Any?
    /// The sidebar's edge, which you drag to resize it.
    private let edgeHandle = SidebarEdgeHandle()
    private var sidebarWidthConstraint: NSLayoutConstraint?
    /// The width while the edge is being dragged; saved to Settings on release.
    private var liveWidth: CGFloat?
    /// Dragged on past the icons: the sidebar hides when the drag ends.
    private var hidesOnRelease = false
    /// The sidebar's width now: while dragging, folded to icons, or as saved.
    var sidebarWidth: CGFloat {
        liveWidth ?? CGFloat(model.settings.sidebarShowsIcons ? SidebarEdgeDrag.iconsWidth : model.settings.sidebarWidth)
    }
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
    /// ⌃Tab's list of recent tabs, in the middle of the page. Never takes clicks.
    private let recentTabs: PassThroughHostingView<RecentTabsOverlay>
    private var layoutConstraints: [NSLayoutConstraint] = []
    private var commandBarOpen = false
    private var downloadsOpen = false
    /// While Downloads is open, the toast shows below it, so neither covers the other.
    private lazy var toastBelowDownloads = toast.topAnchor.constraint(greaterThanOrEqualTo: downloadsPanel.bottomAnchor)
    private var onboardingOpen = false
    private lazy var permissionPopover = PermissionPopover(model: model)
    /// A point on the page's top edge for the permission popover while the full sidebar is hidden.
    private let promptAnchor = PopoverAnchorView()

    init(model: BrowserModel, chrome: WindowChrome, windowState: WindowState) {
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
        chrome.addressAnchorMoved = { [weak self] in Task { @MainActor [weak self] in self?.showPermissionPrompt() } }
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
            showCommandBar(model.commandBar != nil)
            showOnboarding(model.onboarding != nil)
            showLockCover(model.isLocked(in: windowState))
            keepKeyboardOnLockCover(model.isLocked(in: windowState))
            showDownloads(model.isShowingDownloads)
            showScreenshotPicker(model.screenshotPicker)
            showFeatureCard(model.featureCard != nil)
            focusCardIfComposing(model.featureCard?.phase == .composing)
            showReleaseNotes(model.isReleaseNotesShown)
            celebrate(model.celebrations)
            showPermissionPrompt()
        } onChange: {
            Task { @MainActor [weak self] in self?.trackContent() }
        }
    }

    /// The tab's permission question: by the address pill, or hanging from the page's top edge
    /// when the full sidebar isn't showing.
    private func showPermissionPrompt() {
        // The popover floats above the lock cover: a locked window asks nothing, and names no site (PLK-1).
        guard !model.isLocked else { return permissionPopover.close() }
        let settings = model.settings
        if settings.isSidebarVisible, !settings.sidebarShowsIcons, let pill = chrome.addressAnchor, pill.window != nil {
            let edge: NSRectEdge = sidebarSide == .left ? .maxX : .minX
            permissionPopover.show(model.permissionPrompt, at: .init(view: pill, rect: pill.bounds, edge: edge))
        } else {
            permissionPopover.show(model.permissionPrompt, at: .init(view: promptAnchor, rect: promptAnchor.bounds, edge: .minY))
        }
    }

    private func applyLayout(settings: BrowserSettings) {
        let visible = settings.isSidebarVisible
        if visible, chrome.isSidebarPeeking { chrome.isSidebarPeeking = false }
        let peeking = chrome.isSidebarPeeking
        let shown = visible || peeking
        let leading = settings.sidebarPosition == .leading
        let width = sidebarWidth
        sidebarWidthConstraint?.constant = width
        profileSwipe.width = Double(width)
        edgeHandle.isHidden = !visible
        edgeHandle.sidebarOnLeft = sidebarSide == .left
        let constraints = sidebarConstraints(visible: visible, shown: shown, leading: leading, width: width)
        // While the edge is dragged, the layout follows the pointer on this frame, with no animation.
        if window == nil || liveWidth != nil {
            replaceLayout(with: constraints)
            setPeekChrome(peeking ? 1 : 0)
            sidebar.isHidden = !shown
            card.setRoundsSingleCard(visible, duration: 0)
        } else if Motion.reducesMotion {
            fadeSidebar(shown: shown, peeking: peeking, rounded: visible, constraints: constraints)
        } else {
            slideSidebar(shown: shown, peeking: peeking, rounded: visible, constraints: constraints)
        }
        onChromeChange?()
    }

    /// Where the sidebar and the card go. A hidden sidebar waits just past the window's edge.
    private func sidebarConstraints(visible: Bool, shown: Bool, leading: Bool, width: CGFloat) -> [NSLayoutConstraint] {
        let inset = visible ? Self.cardInset : 0
        // The window buttons move into the sidebar on either side, so no strip above the page.
        var constraints = [
            card.topAnchor.constraint(equalTo: topAnchor, constant: inset),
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
        return constraints
    }

    private func replaceLayout(with constraints: [NSLayoutConstraint]) {
        NSLayoutConstraint.deactivate(layoutConstraints)
        layoutConstraints = constraints
        NSLayoutConstraint.activate(constraints)
    }

    /// The peeking sidebar's background and shadow.
    private func setPeekChrome(_ alpha: CGFloat, animated: Bool = false) {
        for view in [peekBackground, peekShadow] as [NSView] {
            if animated { view.animator().alphaValue = alpha } else { view.alphaValue = alpha }
        }
    }

    /// The sidebar slides in or out, and the card's corners round or square with it.
    private func slideSidebar(shown: Bool, peeking: Bool, rounded: Bool, constraints: [NSLayoutConstraint]) {
        replaceLayout(with: constraints)
        // Off screen, the sidebar is hidden too, so VoiceOver and the Tab key don't land in it.
        if shown { sidebar.isHidden = false }
        sidebar.alphaValue = 1
        card.setRoundsSingleCard(rounded, duration: Motion.appKitDuration)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Motion.appKitDuration
            context.timingFunction = PageArea.slideTiming
            context.allowsImplicitAnimation = true
            layoutSubtreeIfNeeded()
            setPeekChrome(peeking ? 1 : 0, animated: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.hideSidebarIfAway() }
        }
    }

    /// Reduce Motion: nothing slides. The sidebar fades in where it lands, or fades out before
    /// it moves away, in Motion.fade's 0.15 s.
    private var pendingFadeConstraints: [NSLayoutConstraint] = []

    private func fadeSidebar(shown: Bool, peeking: Bool, rounded: Bool, constraints: [NSLayoutConstraint]) {
        guard shown || !sidebar.isHidden else {
            replaceLayout(with: constraints)
            card.setRoundsSingleCard(rounded, duration: 0)
            return
        }
        if shown {
            replaceLayout(with: constraints)
            card.setRoundsSingleCard(rounded, duration: 0)
            if sidebar.isHidden {
                sidebar.alphaValue = 0
                sidebar.isHidden = false
            }
        }
        // Kept on self: the completion handler is @Sendable and constraints aren't.
        pendingFadeConstraints = constraints
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            sidebar.animator().alphaValue = shown ? 1 : 0
            setPeekChrome(peeking ? 1 : 0, animated: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !shown, !(self.model.settings.isSidebarVisible || self.chrome.isSidebarPeeking) else { return }
                self.replaceLayout(with: self.pendingFadeConstraints)
                self.card.setRoundsSingleCard(rounded, duration: 0)
                self.hideSidebarIfAway()
            }
        }
    }

    private func hideSidebarIfAway() {
        guard !(model.settings.isSidebarVisible || chrome.isSidebarPeeking) else { return }
        sidebar.isHidden = true
    }

    /// Shows the selected tab, and the tabs beside it when the selected tab is in a split.
    private func showPages(_ shown: WindowContent) {
        let tabs = shown.tabs
        let split = tabs.visibleSplit
        let onScreen: [Tab.ID?] = split?.ids ?? [tabs.selectedID]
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

    private var focusedWebView: NSView? { hostedWebViews[card.focusedCard] }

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
        cancelPeekTimer()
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
            // Swipes switch the front window's profile: none in a window behind it.
            scrollingSidebar = !sidebar.isHidden && sidebar.bounds.contains(point) && model.commandBar == nil && model.isFront(windowState)
        }
        return scrollingSidebar && profileSwipe.handle(event, model: model)
    }

    /// Follows the pointer while the sidebar's edge is dragged: the layout changes on this frame,
    /// with no animation, and nothing is saved until the drag ends.
    /// Narrower than its narrowest width it folds to icons, and narrower still it fades: letting go hides it.
    private func dragEdge(to proposed: CGFloat) {
        let result = SidebarEdgeDrag.result(for: Double(proposed), folded: model.settings.sidebarShowsIcons)
        let hides = result == .hidden
        if hides != hidesOnRelease {
            hidesOnRelease = hides
            sidebar.animator().alphaValue = hides ? 0.4 : 1
            Haptics.tap(.alignment)
        }
        guard case .width(let saved) = result else {
            if !model.settings.sidebarShowsIcons {
                model.perform(CommandInvocation(.sidebarShowIcons, ["on": .boolean(true)]))
                Haptics.tap(.alignment)
            }
            liveWidth = CGFloat(SidebarEdgeDrag.iconsWidth)
            applyLayout(settings: model.settings)
            return
        }
        // Unfolding lands on the narrowest width, which taps below.
        if model.settings.sidebarShowsIcons { model.perform(CommandInvocation(.sidebarShowIcons, ["on": .boolean(false)])) }
        let range = BrowserSettings.sidebarWidths
        var width = CGFloat(saved)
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
        if hidesOnRelease {
            hidesOnRelease = false
            sidebar.alphaValue = 1
            // It comes back as it went: folded to icons.
            model.perform(CommandInvocation(.sidebarToggle))
            return
        }
        if model.settings.sidebarShowsIcons { return applyLayout(settings: model.settings) }
        model.perform(CommandInvocation(.sidebarSetWidth, ["width": .integer(Int(width))]))
        applyLayout(settings: model.settings)
    }

    /// With the sidebar hidden, resting the pointer at its edge shows it over the page, like Arc.
    /// It goes away once the pointer moves well past it, leaves the window, on Esc or a click in the page.
    private func peekIfAtEdge(_ event: NSEvent) {
        guard event.window === window, !model.settings.isSidebarVisible, model.commandBar == nil else { return cancelPeekTimer() }
        let fromEdge = distanceFromSidebarEdge(event.locationInWindow)
        if !chrome.isSidebarPeeking {
            if fromEdge <= 4 { schedulePeek() } else { cancelPeekTimer() }
        } else if fromEdge > sidebarWidth + 24 {
            setSidebarPeeking(false)
        }
    }

    /// How far a point in the window is from the edge the sidebar comes from; below 0 outside the window.
    private func distanceFromSidebarEdge(_ locationInWindow: NSPoint) -> CGFloat {
        let point = convert(locationInWindow, from: nil)
        guard point.y >= bounds.minY, point.y <= bounds.maxY else { return -1 }
        return sidebarSide == .left ? point.x : bounds.width - point.x
    }

    /// The side of the window the sidebar is on. Leading and trailing constraints already flip
    /// for a right-to-left language; anything measured in points from the left asks this.
    var sidebarSide: ScreenSide { model.settings.sidebarPosition.side(in: readingDirection) }

    /// The sidebar peeks after the pointer rests at the edge for 150 ms, so passing by on the way
    /// to the Dock or another window doesn't open it, and never while a mouse button is held
    /// (dragging a file or selecting text up to the edge).
    private func schedulePeek() {
        guard peekTimer == nil, NSEvent.pressedMouseButtons == 0 else { return }
        peekTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self, !Task.isCancelled else { return }
            self.peekTimer = nil
            guard NSEvent.pressedMouseButtons == 0, self.model.commandBar == nil, let window = self.window else { return }
            let fromEdge = self.distanceFromSidebarEdge(window.mouseLocationOutsideOfEventStream)
            if fromEdge >= 0, fromEdge <= 4 { self.setSidebarPeeking(true) }
        }
    }

    private func cancelPeekTimer() {
        peekTimer?.cancel()
        peekTimer = nil
    }

    func setSidebarPeeking(_ peeking: Bool) {
        cancelPeekTimer()
        guard chrome.isSidebarPeeking != peeking, !model.settings.isSidebarVisible || !peeking else { return }
        chrome.isSidebarPeeking = peeking
        applyLayout(settings: model.settings)
    }

    /// A click on the page, outside the floating sidebar, puts it away. The click still reaches the page.
    private func endPeek(clickingAt event: NSEvent) {
        guard chrome.isSidebarPeeking, event.window === window else { return }
        if !sidebar.bounds.contains(sidebar.convert(event.locationInWindow, from: nil)) { setSidebarPeeking(false) }
    }

    /// Esc while the sidebar peeks puts it away, and goes no further.
    private func endPeek(escape event: NSEvent) -> Bool {
        guard chrome.isSidebarPeeking, event.window === window, event.keyCode == 53, model.commandBar == nil else { return false }
        setSidebarPeeking(false)
        return true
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

    /// Whether a view is part of the command bar, such as its search field while you type.
    func isInCommandBar(_ view: NSView) -> Bool { view.isDescendant(of: commandBar) }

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

    /// Like the command bar: on screen at once, hidden only after its card has gone up, so it
    /// never takes clicks or VoiceOver's attention while closed.
    private func showDownloads(_ open: Bool) {
        guard downloadsOpen != open else { return }
        downloadsOpen = open
        toastBelowDownloads.isActive = open
        if open {
            downloadsPanel.isHidden = false
        } else {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Motion.reducesMotion ? 150 : 300))
                guard let self, !self.downloadsOpen else { return }
                self.downloadsPanel.isHidden = true
            }
        }
    }

    /// Covers the window at once and takes the keyboard, so typing can't reach the page behind it.
    private func showLockCover(_ locked: Bool) {
        guard lockCover.isHidden == locked else { return }
        lockCover.isHidden = !locked
        window?.makeFirstResponder(locked ? lockCover : focusedWebView)
        if locked { Self.closeWindowsShowingProfileData() }
    }

    /// The Library, the Task Manager and Settings show the profile's history, tabs and sites in
    /// windows of their own, which the cover doesn't reach. They close when the window locks, and
    /// their commands can't open them again until it's unlocked (PLK-1).
    private static func closeWindowsShowingProfileData() {
        for window in NSApp.windows {
            let controller = window.windowController
            if controller is LibraryWindowController || controller is TaskManagerWindowController || controller is SettingsWindowController {
                window.close()
            }
        }
    }

    /// Whatever else gave the keyboard back to the page meanwhile, the cover takes it again.
    private func keepKeyboardOnLockCover(_ locked: Bool) {
        guard locked, (window?.firstResponder as? NSView)?.isDescendant(of: lockCover) != true else { return }
        window?.makeFirstResponder(lockCover)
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

/// The shadow under the peeking sidebar. A view of its own, because the sidebar's background
/// clips to its rounded corners and would cut its shadow off.
private final class PeekShadowView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.2
        layer?.shadowRadius = 14
        layer?.shadowOffset = CGSize(width: 0, height: -4)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        // CGPath refuses corners wider than half the rectangle, as at launch when it's empty.
        let radius = min(CornerRadius.card, bounds.width / 2, bounds.height / 2)
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
}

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
