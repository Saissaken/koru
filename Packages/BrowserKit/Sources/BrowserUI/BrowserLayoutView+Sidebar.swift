import AppKit
import BrowserCore

/// The sidebar: where it goes, how it slides, fades and peeks, and the edge that resizes it.
extension BrowserLayoutView {
    func applyLayout(settings: BrowserSettings) {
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
        if window != nil { watchPointerForPeek(!visible) }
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

    /// Sends trackpad scrolls that start over the sidebar to the profile swipe. The whole gesture,
    /// momentum included, goes there, even if the pointer drifts onto the page.
    func swipeSidebar(_ event: NSEvent) -> Bool {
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
    func dragEdge(to proposed: CGFloat) {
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

    func endEdgeDrag() {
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
    func peekIfAtEdge(_ event: NSEvent) {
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

    /// Every pointer move goes through `peekIfAtEdge` only while the sidebar is hidden (peeking
    /// included, so moving away ends the peek); with the sidebar on screen nothing watches.
    func watchPointerForPeek(_ on: Bool) {
        if on, moveMonitor == nil {
            moveMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
                MainActor.assumeIsolated { self?.peekIfAtEdge(event) }
                return event
            }
        } else if !on {
            cancelPeekTimer()
            if let moveMonitor { NSEvent.removeMonitor(moveMonitor) }
            moveMonitor = nil
        }
    }

    /// Whether the window can be seen: not covered by other windows, minimized or on another
    /// Space. While it can't, the sidebar's spinners stop (`WindowChrome.isWindowVisible`).
    func watchOcclusion(of newWindow: NSWindow?) {
        if let occlusionObserver { NotificationCenter.default.removeObserver(occlusionObserver) }
        occlusionObserver = nil
        guard let newWindow else { return }
        chrome.isWindowVisible = newWindow.occlusionState.contains(.visible)
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: newWindow, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                let visible = window.occlusionState.contains(.visible)
                if self.chrome.isWindowVisible != visible { self.chrome.isWindowVisible = visible }
            }
        }
    }

    func cancelPeekTimer() {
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
    func endPeek(clickingAt event: NSEvent) {
        guard chrome.isSidebarPeeking, event.window === window else { return }
        if !sidebar.bounds.contains(sidebar.convert(event.locationInWindow, from: nil)) { setSidebarPeeking(false) }
    }

    /// Esc while the sidebar peeks puts it away, and goes no further.
    func endPeek(escape event: NSEvent) -> Bool {
        guard chrome.isSidebarPeeking, event.window === window, event.keyCode == 53, model.commandBar == nil else { return false }
        setSidebarPeeking(false)
        return true
    }
}
