import AppKit
import BrowserCore

/// What opens over the page and takes the keyboard while it's open: the command bar, the
/// welcome tour, Downloads, a feature's card, the Release Notes, the screenshot picker and the
/// lock cover, plus the confetti.
extension BrowserLayoutView {
    /// Shown with a card, hidden a moment after it goes, once its closing animation has played.
    func showFeatureCard(_ shown: Bool) {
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
    func focusCardIfComposing(_ composing: Bool) {
        guard composing, model.commandBar == nil else { return }
        window?.makeFirstResponder(featureCardHost)
    }

    func showReleaseNotes(_ open: Bool) {
        guard releaseNotesPanel.isHidden == open else { return }
        releaseNotesPanel.isHidden = !open
        if open {
            // So Esc reaches the panel's close button, not the page.
            window?.makeFirstResponder(releaseNotesPanel)
        } else if let webView = focusedWebView {
            window?.makeFirstResponder(webView)
        }
    }

    /// Every window on screen plays the confetti, the ones behind too.
    func celebrate(_ count: Int) {
        guard count > shownCelebrations else { return }
        shownCelebrations = count
        confetti.burst()
    }

    /// Hidden when closed so it never takes clicks meant for the page.
    /// The overlay stays on screen a moment after closing, so the bar can animate away.
    func showCommandBar(_ open: Bool) {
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
    func showDownloads(_ open: Bool) {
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

    /// Like the command bar: on screen at once, hidden only after it has faded away.
    func showOnboarding(_ open: Bool) {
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

    /// The screenshot picker covers the page and takes the keyboard, for Esc, while it's open.
    func showScreenshotPicker(_ mode: ScreenshotMode?) {
        let wasOpen = screenshotOverlay.mode != nil
        screenshotOverlay.mode = mode
        screenshotOverlay.isHidden = mode == nil
        if mode != nil, !wasOpen {
            window?.makeFirstResponder(screenshotOverlay)
        } else if mode == nil, wasOpen, model.commandBar == nil, let webView = focusedWebView {
            window?.makeFirstResponder(webView)
        }
    }

    /// Covers the window at once and takes the keyboard, so typing can't reach the page behind it.
    func showLockCover(_ locked: Bool) {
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
    func keepKeyboardOnLockCover(_ locked: Bool) {
        guard locked, (window?.firstResponder as? NSView)?.isDescendant(of: lockCover) != true else { return }
        window?.makeFirstResponder(lockCover)
    }
}
