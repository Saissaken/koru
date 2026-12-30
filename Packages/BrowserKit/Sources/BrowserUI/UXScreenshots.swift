#if DEBUG
import AppKit
import BrowserCore
import SwiftUI
import WebKit

/// Launch with `-UXScreenshots YES` to walk the main screens and save a picture of each, in Light
/// and Dark, then quit. CI uploads them so a UI change can be looked at in the PR without a Mac.
/// See docs/audits/UX_AUDIT.md. Pictures are drawn from the views, so Liquid Glass shows as its
/// fallback; the page itself comes from WebKit's own snapshot.
@MainActor
enum UXScreenshots {
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "UXScreenshots") }

    /// Inside the sandbox's own temporary folder. CI reads the path from the log.
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("UXScreenshots", isDirectory: true)

    static func run(model: BrowserModel) {
        Task { @MainActor in
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            SmokeTest.say("UXSHOTS DIR \(folder.path)")
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                NSApp.appearance = NSAppearance(named: appearance)
                await walk(model: model, suffix: name)
            }
            SmokeTest.say("UXSHOTS OK")
            exit(0)
        }
    }

    /// Every state worth a look, in the order a new person meets them.
    private static func walk(model: BrowserModel, suffix: String) async {
        model.showOnboarding()
        for step in model.onboardingSteps {
            // The welcome page draws its mark for about 1.5 s.
            await shoot("00-welcome-\(step.rawValue + 1)-\(step)", suffix, wait: .milliseconds(step == .welcome ? 1800 : 900))
            model.moveOnboarding(by: 1)
        }
        closeAllTabs(model)
        model.newTab()
        await shoot("01-first-run-command-bar", suffix)
        model.dismissCommandBar()
        await shoot("02-no-tabs", suffix)

        await open(model, "https://example.com")
        await open(model, "https://www.apple.com")
        await shoot("03-tabs", suffix)
        await shootProfileName(suffix)
        await shootManyProfiles(model, suffix)
        await shootDrag(model, suffix)
        await shootPermissionPopover(model, suffix)
        model.openCommandBar(.currentTab)
        await shoot("04-command-bar-address", suffix)
        model.dismissCommandBar()

        // Port 9 is one WebKit refuses outright; 65530 is a plain port nothing listens on.
        await open(model, "http://127.0.0.1:9/")
        await shoot("05-error-page", suffix)
        if let tab = model.tabs.selectedID {
            let state = model.state(of: tab)
            SmokeTest.say("UXSTATE 05 failure=\(state?.failure ?? "nil") url=\(state?.url?.absoluteString ?? "nil") title=\(state?.title ?? "") loading=\(state?.isLoading ?? false)")
        }
        await open(model, "http://127.0.0.1:65530/")
        await shoot("05b-error-page-refused-connection", suffix)

        model.showDownloads(true)
        model.showToast(String(localized: "Link Copied"), symbol: "link")
        await shoot("06-downloads-and-toast", suffix, wait: .milliseconds(400))
        model.showDownloads(false)

        model.settings.isSidebarVisible = false
        await shoot("07-sidebar-hidden", suffix)
        model.settings.isSidebarVisible = true

        for pane in SettingsPane.allCases {
            _ = try? await model.run(CommandInvocation(.settingsOpen, ["pane": .string(pane.rawValue)]))
            await shoot("10-settings-\(pane.rawValue)", suffix, window: settingsWindow)
        }
        settingsWindow?.close()
        NSApp.windows.first { $0.isVisible && $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    }

    /// The pointer over the first profile's icon: its name on a glass label above it.
    private static func shootProfileName(_ suffix: String) async {
        guard let window = browserWindow, let root = window.contentView,
              let sidebar = root.subviews.lazy.compactMap({ $0 as? NSHostingView<SidebarView> }).first else { return }
        // The first icon: 8 points of margin, then the middle of a 32 × 30 button.
        let bottom = sidebar.isFlipped ? sidebar.bounds.maxY - 23 : 23
        hover(sidebar, at: sidebar.convert(NSPoint(x: 24, y: bottom), to: nil), in: window)
        await shoot("03c-profile-name", suffix)
        hover(sidebar, at: sidebar.convert(NSPoint(x: 24, y: sidebar.bounds.midY), to: nil), in: window)
    }

    /// Seven profiles with long lists, as an import from Arc brings: at rest, then halfway through
    /// a swipe from one to the other.
    private static func shootManyProfiles(_ model: BrowserModel, _ suffix: String) async {
        let start = model.activeProfile.id
        let before = Set(model.profiles.profiles.map(\.id))
        SmokeTest.addImportedProfiles(to: model, count: 6)
        await shoot("03d-many-profiles", suffix)
        // The label of a favorite in the second row, over the tiles around it.
        if let window = browserWindow, let sidebar = window.contentView?.subviews.lazy.compactMap({ $0 as? NSHostingView<SidebarView> }).first {
            hover(sidebar, at: sidebar.convert(NSPoint(x: 91, y: sidebar.isFlipped ? 158 : sidebar.bounds.maxY - 158), to: nil), in: window)
            await shoot("03f-favorite-name", suffix)
            hover(sidebar, at: sidebar.convert(NSPoint(x: 24, y: sidebar.bounds.midY), to: nil), in: window)
        }
        if let layout = browserWindow?.contentView as? BrowserLayoutView {
            layout.profileSwipe.holdHalfway(model, step: -1)
            await shoot("03e-profile-swipe-halfway", suffix)
            layout.profileSwipe.letGo()
        }
        model.switchProfile(to: start)
        for id in model.profiles.profiles.map(\.id) where !before.contains(id) { await model.deleteProfile(id) }
    }

    /// An open tab held over the pinned tabs, a folder and the favorites, then a favorite over the tabs.
    private static func shootDrag(_ model: BrowserModel, _ suffix: String) async {
        let start = model.activeProfile.id
        let profile = SmokeTest.addDragProfile(to: model)
        try? await Task.sleep(for: .milliseconds(600))
        for (shot, name, target) in [("1-to-pinned", "Open 2", "Pinned 2"), ("2-to-folder", "Open 2", "Filed 2"), ("3-to-favorites", "Open 2", "Fav 2"), ("4-favorite-to-tabs", "Fav 3", "Open 3"), ("5-folder", "Work", "Open 3")] {
            await shootDrag(shot, name, onto: target, model, suffix)
        }
        model.settings.sidebarShowsIcons = true
        try? await Task.sleep(for: .milliseconds(900))
        await shootDrag("6-icons", "Open 2", onto: "Pinned 2", model, suffix)
        model.settings.sidebarShowsIcons = false
        try? await Task.sleep(for: .milliseconds(900))
        model.switchProfile(to: start)
        await model.deleteProfile(profile)
    }

    private static func shootDrag(_ shot: String, _ name: String, onto target: String, _ model: BrowserModel, _ suffix: String) async {
        guard let mouse = SidebarMouse(model: model), let from = mouse.middle(of: name), let to = mouse.middle(of: target) else { return }
        // Held a little aside, so the slot shows under the card.
        let held = CGPoint(x: to.x + 14, y: to.y + 9)
        try? await mouse.press(at: from)
        try? await mouse.move(from: from, to: held)
        await shoot("03g-drag-\(shot)", suffix)
        mouse.escape()
        try? await mouse.release(at: held)
        try? await mouse.settle()
    }

    /// Moves the pointer there and tells the view, since a warp alone sends no event.
    private static func hover(_ view: NSView, at point: NSPoint, in window: NSWindow) {
        let onScreen = window.convertPoint(toScreen: point)
        CGWarpMouseCursorPosition(CGPoint(x: onScreen.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - onScreen.y))
        guard let event = NSEvent.mouseEvent(
            with: .mouseMoved, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0
        ) else { return }
        view.mouseMoved(with: event)
    }

    /// A site asking for the camera: the popover by the address pill, then with the sidebar hidden
    /// (it hangs from the page). The popover is its own window, so only CI's screen capture shows it.
    private static func shootPermissionPopover(_ model: BrowserModel, _ suffix: String) async {
        guard let tab = model.tabs.selectedID else { return }
        let page = model.page(for: tab)
        // A "Don't Allow" lasts until Koru quits, so the second pass asks for something else.
        let request = PermissionRequest(site: "www.apple.com", permissions: [suffix == "light" ? .camera : .microphone], isVisible: true)
        let asking = Task { await model.session.decide(request, in: page.webView) }
        await shoot("03a-permission-popover", suffix)
        model.settings.isSidebarVisible = false
        await shoot("03b-permission-popover-sidebar-hidden", suffix)
        model.settings.isSidebarVisible = true
        _ = try? await model.run(CommandInvocation(.permissionsAnswerRequest, ["allow": .boolean(false), "remember": .boolean(false)]))
        _ = await asking.value
    }

    private static func open(_ model: BrowserModel, _ address: String) async {
        _ = try? await model.run(CommandInvocation(.tabsOpen, ["text": .string(address), "newTab": .boolean(true)]))
        let deadline = ContinuousClock.now + .seconds(8)
        while ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(200))
            if model.tabs.selectedID.flatMap(model.state(of:))?.isLoading == false { break }
        }
    }

    private static func closeAllTabs(_ model: BrowserModel) {
        while model.tabs.selected != nil { model.closeSelected() }
    }

    private static var settingsWindow: NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.title == String(localized: "Settings") }
    }

    private static var browserWindow: NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.contentView is BrowserLayoutView }
    }

    /// Waits for animations to settle, then saves the window as `<name>-<suffix>.png`.
    private static func shoot(_ name: String, _ suffix: String, window: NSWindow? = nil, wait: Duration = .milliseconds(900)) async {
        try? await Task.sleep(for: wait)
        // CI also takes a real screen capture when it sees this line, glass and all.
        SmokeTest.say("UXSHOT \(name)-\(suffix)")
        guard let window = window ?? browserWindow ?? NSApp.mainWindow, let root = window.contentView?.superview else { return }
        let image = await render(root)
        guard let data = image.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: folder.appendingPathComponent("\(name)-\(suffix).png"))
        // Time for CI's screen capture before the next state.
        try? await Task.sleep(for: .milliseconds(600))
    }

    /// The window's views, with each web page drawn from WebKit's snapshot where the views can't show it.
    private static func render(_ root: NSView) async -> NSBitmapImageRep {
        root.layoutSubtreeIfNeeded()
        guard let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { return NSBitmapImageRep() }
        root.cacheDisplay(in: root.bounds, to: bitmap)
        let pages = webViews(in: root).filter { !$0.isHiddenOrHasHiddenAncestor && $0.bounds.width > 1 }
        guard !pages.isEmpty, let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return bitmap }
        var snapshots: [(NSImage, NSRect)] = []
        for page in pages {
            if let image = try? await page.takeSnapshot(configuration: nil) {
                snapshots.append((image, page.convert(page.bounds, to: root)))
            }
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        for (image, rect) in snapshots {
            NSGraphicsContext.saveGraphicsState()
            // The card's rounded corners clip the page in the window; do the same here.
            NSBezierPath(roundedRect: rect, xRadius: PageArea.cornerRadius, yRadius: PageArea.cornerRadius).addClip()
            image.draw(in: rect)
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    private static func webViews(in view: NSView) -> [WKWebView] {
        if let webView = view as? WKWebView { return [webView] }
        return view.subviews.flatMap(webViews(in:))
    }
}
#endif
