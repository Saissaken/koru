#if DEBUG
import AppKit
import BrowserCore
import Foundation

/// Launch with `-Walkthrough YES` to tour the main features at a person's pace, so a screen
/// recording of the run shows what Koru does. `.github/workflows/walkthrough.yml` records it before
/// a stable release and puts the video on the release.
///
/// It is also an end to end test: every scene checks what it shows. A scene that fails is reported
/// and the tour goes on, so one broken feature doesn't cut the video short. The app exits with 1
/// when any scene failed.
///
/// Each scene prints `WALKTHROUGH-SCENE <unix time> | <title> | <detail>`. The workflow turns those
/// lines into titles and chapters on the video. `WALKTHROUGH-HERO <unix time> <focus>` marks the
/// moment a scene shows its feature and where it is on the window, and `WALKTHROUGH-KEYS <start>
/// <end>` a burst of typing: the promo cut starts its shot there, zooms in and adds key sounds.
@MainActor
enum Walkthrough {
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "Walkthrough") }

    struct Scene {
        let title: String
        let detail: String
        let play: @MainActor (BrowserModel) async throws -> Void
    }

    static func run(model: BrowserModel) {
        Task { @MainActor in
            fitWindowToScreen()
            quietFundraisingBanners(model)
            try? await pause(2)
            var failed: [String] = []
            for scene in scenes {
                SmokeTest.say("WALKTHROUGH-SCENE \(Date().timeIntervalSince1970) | \(scene.title) | \(scene.detail)")
                do {
                    try await scene.play(model)
                } catch {
                    failed.append(scene.title)
                    SmokeTest.say("  ✗ \(scene.title): \(error)")
                }
                model.dismissCommandBar()
                try? await pause(1.5)
            }
            SmokeTest.say("WALKTHROUGH-END \(Date().timeIntervalSince1970)")
            if failed.isEmpty {
                SmokeTest.say("WALKTHROUGH OK: \(scenes.count) scenes")
                exit(0)
            }
            SmokeTest.say("WALKTHROUGH FAILED: \(failed.count) of \(scenes.count) scenes (\(failed.joined(separator: ", ")))")
            exit(1)
        }
    }

    // MARK: The tour

    static let scenes: [Scene] = [
        Scene(title: "Start with ⌘T", detail: "One bar for addresses, searches, tabs and commands") { model in
            try SmokeTest.expect(model.commandBar != nil, "first launch opens the command bar")
            try await pause(1.5)
            hero(.commandBar)
            try await typeInCommandBar(model, "en.wikipedia.org/wiki/Koru")
            try await waitForPage(model, titled: "Koru")
            hero(.page)
            try await scroll(model)
        },
        Scene(title: "One bar for everything", detail: "Search a site, change a setting, find a page by what it's about") { model in
            // A site's keyword searches that site.
            model.newTab()
            hero(.commandBar)
            try await typeInCommandBar(model, "wiki fern", submit: false)
            try await choose(model, "wiki fern") { if case .searchSite = $0 { true } else { false } }
            try await waitForLoad(model)
            try await pause(1.2)
            hero(.page)
            try await pause(2)
            // A setting by name: the page turns dark.
            model.openCommandBar(.currentTab)
            hero(.commandBar)
            try await typeInCommandBar(model, "dark", submit: false)
            try await choose(model, "dark") { if case .command(let entry) = $0 { entry.invocation.id == .darkPagesToggleForSite } else { false } }
            try await pause(0.3)
            hero(.page)
            try await pause(2.5)
            // Any action is a command: the sidebar moves to the other side.
            model.openCommandBar(.currentTab)
            hero(.commandBar)
            try await typeInCommandBar(model, "move sidebar", submit: false)
            try await choose(model, "move sidebar") { if case .command(let entry) = $0 { entry.invocation.id == .sidebarSwitchSide } else { false } }
            try await pause(0.3)
            hero(.window)
            try await pause(2.5)
            try await model.run(CommandInvocation(.sidebarSwitchSide))
            try await model.run(CommandInvocation(.darkPagesToggleForSite))
            try await pause(1)
            // By meaning: words that aren't in the title find the Koru page, once it's indexed.
            try? await SmokeTest.waitUntil("the Koru page is indexed", timeout: .seconds(20)) { !model.session.semantic.index.isEmpty }
            model.openCommandBar(.currentTab)
            hero(.commandBar)
            let meaning = "spiral shape of a new fern"
            try await typeInCommandBar(model, meaning, submit: false)
            try await pause(1.5)
            let related = await model.relatedSuggestions(for: meaning)
            if let koru = related.first(where: { $0.pageURL?.absoluteString.contains("Koru") == true }) {
                model.perform(koru)
                try await pause(0.3)
                hero(.page)
                try await pause(2.5)
            } else {
                // Search by meaning found nothing on this Mac: the tour goes on without it.
                SmokeTest.say("WALKTHROUGH-NOTE search by meaning found no Koru page")
                model.dismissCommandBar()
            }
        },
        Scene(title: "Search as you type", detail: "Your search engine, without leaving the keyboard") { model in
            model.newTab()
            hero(.commandBar)
            try await typeInCommandBar(model, "how do web browsers work")
            try await waitForLoad(model)
            try await pause(2)
        },
        Scene(title: "Tabs in the sidebar", detail: "Vertical tabs that stay out of the way") { model in
            try await open(model, "https://www.apple.com/macos/")
            try await open(model, "https://github.com/Saissaken/koru")
            hero(.sidebar)
            for _ in 0..<3 {
                try await model.run(CommandInvocation(.tabsPrevious))
                try await pause(1.2)
            }
            try await model.run(CommandInvocation(.tabsSelectPosition, ["position": .integer(9)]))
            try await pause(1.5)
        },
        Scene(title: "Split view", detail: "Two tabs side by side") { model in
            try await model.run(CommandInvocation(.splitOpen))
            try await pause(0.4)
            hero(.window)
            try await pause(2.6)
            try await model.run(CommandInvocation(.splitSwap))
            try await pause(2)
            try await model.run(CommandInvocation(.splitClose))
            try await pause(1)
        },
        Scene(title: "Everything is a command", detail: "Type what you want: every action is in ⌘T") { model in
            model.newTab()
            hero(.commandBar)
            try await typeInCommandBar(model, "dark pages", submit: false)
            try await pause(2.5)
            model.dismissCommandBar()
            try await model.run(CommandInvocation(.darkPagesToggleForSite))
            hero(.page)
            try await pause(3)
            try await model.run(CommandInvocation(.darkPagesToggleForSite))
            try await pause(1.5)
        },
        Scene(title: "Find, zoom and favorites", detail: "The basics, all from the keyboard") { model in
            try await model.run(CommandInvocation(.pageFindText, ["text": .string("browser")]))
            hero(.page)
            try await pause(2.5)
            hideFindBar()
            try await model.run(CommandInvocation(.pageZoomIn))
            try await pause(1)
            try await model.run(CommandInvocation(.pageZoomIn))
            try await pause(1.5)
            try await model.run(CommandInvocation(.pageActualSize))
            try await model.run(CommandInvocation(.favoritesToggle))
            try await pause(2)
        },
        Scene(title: "Know who you're talking to", detail: "The lock shows the connection and the certificate") { model in
            try await model.run(CommandInvocation(.siteInfo))
            try SmokeTest.expect(model.isSiteInfoShown, "site info shows its popover")
            try await pause(0.5)
            hero(.address)
            try await pause(3)
            model.isSiteInfoShown = false
        },
        Scene(title: "Private by default", detail: "Ads, trackers and cookie banners blocked") { model in
            try await open(model, "https://www.theverge.com")
            hero(.page)
            try await scroll(model)
            let status = try await model.run(CommandInvocation(.adblockStatus)).text
            SmokeTest.say("    ad blocker: \(status.prefix(200))")
        },
        Scene(title: "Private windows", detail: "Nothing kept after you close it") { model in
            try await model.run(CommandInvocation(.privateOpen))
            try await pause(1.5)
            try await typeInCommandBar(model, "duckduckgo.com")
            // The private window's page draws a moment after it loads.
            try await pause(2.5)
            hero(.window)
            try await pause(3)
            try await model.run(CommandInvocation(.privateClose))
            try await pause(1)
        },
        Scene(title: "Profiles", detail: "Work and personal, each with its own sign-ins") { model in
            try await model.run(CommandInvocation(.profilesNew, ["name": .string("Work")]))
            try await pause(1.5)
            try await open(model, "https://news.ycombinator.com")
            hero(.sidebar)
            try await pause(2)
            try await model.run(CommandInvocation(.profilesSwitchPosition, ["position": .integer(1)]))
            try await pause(2)
        },
        Scene(title: "Agents can browse with you", detail: "Connect an AI over MCP: it works in its own tabs") { model in
            let agent = CommandSource.agent("Walkthrough")
            try await model.run(CommandInvocation(.tabsOpen, ["text": .string("https://en.wikipedia.org/wiki/Special:Search"), "newTab": .boolean(true)]), from: agent)
            try await model.run(CommandInvocation(.agentsFollow))
            try await waitForLoad(model)
            try await pause(1.5)
            hero(.page)
            try await model.run(CommandInvocation(.pageType, ["text": .string("Koru"), "selector": .string("input[name=search]")]), from: agent)
            try await pause(1.5)
            // By selector: the field's ref goes stale once the page's suggestions redraw it.
            try await model.run(CommandInvocation(.pagePress, ["key": .string("Enter"), "selector": .string("input[name=search]")]), from: agent)
            try await pause(3)
            let text = try await model.run(CommandInvocation(.pageRead), from: agent).text
            try SmokeTest.expect(text.contains("Koru"), "the agent searched and read the page")
            try await model.run(CommandInvocation(.agentsFollow))
            try await pause(1)
        },
        Scene(title: "Downloads", detail: "Progress in the sidebar and the Dock") { model in
            try await model.run(CommandInvocation(.downloadsStart, ["url": .string("https://www.w3.org/WAI/WCAG21/working-examples/pdf-table/table.pdf")]))
            try await model.run(CommandInvocation(.downloadsShow))
            try await pause(0.5)
            hero(.sidebar)
            try await pause(2.5)
            model.showDownloads(false)
        },
        Scene(title: "Make it yours", detail: "Settings, shortcuts and the sidebar on either side") { model in
            try await model.run(CommandInvocation(.sidebarSwitchSide))
            hero(.window)
            try await pause(2)
            try await model.run(CommandInvocation(.sidebarSwitchSide))
            try await pause(1)
            try await model.run(CommandInvocation(.settingsOpen, ["pane": .string("general")]))
            try await pause(2.5)
            try await model.run(CommandInvocation(.settingsOpen, ["pane": .string("shortcuts")]))
            try await pause(2.5)
            closeSettings()
        },
        Scene(title: "What's new", detail: "Every update tells you what changed") { model in
            // As the first launch after an update: confetti, then the newest build's notes.
            let notes = BrowserApplication.bundledReleaseNotes
            if let newest = notes.releases.first?.title {
                model.lastLaunchStore.save(["version": ""], with: .shared)
                model.seenNotesStore.save([], with: .shared)
                model.loadReleaseNotes(notes, version: newest, channel: "stable")
            } else {
                try await model.run(CommandInvocation(.appWhatsNew))
            }
            try SmokeTest.expect(!model.whatsNew.isEmpty, "What's New shows the newest build's lines")
            try await pause(0.5)
            hero(.sidebarFoot)
            try await pause(3.5)
            model.dismissWhatsNew()
            try await pause(1)
        },
    ]

    // MARK: Helpers

    /// Where on the window a scene's feature shows, for the promo cut to zoom in on.
    enum Focus: String {
        case window, page, commandBar, sidebar, address
        /// The bottom of the sidebar, where What's New and downloads sit.
        case sidebarFoot
    }

    static func hero(_ focus: Focus) {
        SmokeTest.say("WALKTHROUGH-HERO \(Date().timeIntervalSince1970) \(focus.rawValue)")
    }

    static func pause(_ seconds: Double) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    /// Types into the focused command bar a key at a time, as a person would, then presses Enter.
    /// Without keyboard focus (a window that isn't key) it runs the first suggestion directly.
    static func typeInCommandBar(_ model: BrowserModel, _ text: String, submit: Bool = true) async throws {
        if model.commandBar == nil { model.newTab() }
        try await pause(0.6)
        let field = NSApp.windows.lazy.compactMap { $0.firstResponder as? NSTextView }.first
        // ⌘T may bring back what was typed a minute ago: type over it.
        field?.selectAll(nil)
        let start = Date().timeIntervalSince1970
        for character in text {
            field?.insertText(String(character), replacementRange: field?.selectedRange() ?? NSRange(location: NSNotFound, length: 0))
            try await pause(Double.random(in: 0.05...0.11))
        }
        SmokeTest.say("WALKTHROUGH-KEYS \(start) \(Date().timeIntervalSince1970)")
        try await pause(0.8)
        guard submit else { return }
        guard let first = model.suggestions(for: text).first else { return try SmokeTest.expect(false, "suggestions for \(text)") }
        model.perform(first)
    }

    /// Runs the line of ⌘T that `wanted` picks for what was typed, as Return would on the first line.
    static func choose(_ model: BrowserModel, _ text: String, _ wanted: (CommandSuggestion) -> Bool) async throws {
        let lines = model.suggestions(for: text)
        guard let line = lines.first(where: wanted) else { return try SmokeTest.expect(false, "⌘T offers what \(text) asks for") }
        model.perform(line)
    }

    /// Wikipedia's seasonal fundraising banner covers half the page in the films. While the tour
    /// runs, the page on screen hides it (a style rule, so a banner added later stays hidden too).
    static func quietFundraisingBanners(_ model: BrowserModel) {
        let hide = """
            if (location.hostname.endsWith('wikipedia.org') && !document.getElementById('koru-walkthrough-quiet')) {
              const style = document.createElement('style');
              style.id = 'koru-walkthrough-quiet';
              style.textContent = '#siteNotice, #centralNotice, .frb, .cn-fundraising { display: none !important; }';
              (document.head || document.documentElement).appendChild(style);
            }
            """
        Task { @MainActor in
            while true {
                _ = try? await model.selectedPage?.webView.evaluateJavaScript(hide)
                try? await pause(0.1)
            }
        }
    }

    static func open(_ model: BrowserModel, _ address: String) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string(address), "newTab": .boolean(true)]))
        try await waitForLoad(model)
        try await pause(2)
    }

    static func waitForLoad(_ model: BrowserModel) async throws {
        try await SmokeTest.waitUntil("the page loads", timeout: .seconds(20)) {
            model.tabs.selectedID.flatMap(model.state(of:))?.isLoading == false
        }
    }

    static func waitForPage(_ model: BrowserModel, titled title: String) async throws {
        try await SmokeTest.waitUntil("\(title) loads", timeout: .seconds(20)) {
            model.tabs.selected?.displayTitle.contains(title) == true
        }
        try await pause(1.5)
    }

    /// A slow scroll down and back, so the page is seen moving.
    static func scroll(_ model: BrowserModel) async throws {
        for direction in ["down", "down", "up"] {
            _ = try? await model.selectedPage?.webView.evaluateJavaScript(
                "window.scrollBy({top: \(direction == "down" ? 450 : -900), behavior: 'smooth'})")
            try await pause(1.4)
        }
    }

    /// The browser window fills most of the screen, centered, so the recording is the browser.
    static func fitWindowToScreen() {
        guard let window = NSApp.windows.first(where: { $0.windowController is BrowserWindowController }),
              let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        window.setFrame(visible.insetBy(dx: visible.width * 0.04, dy: visible.height * 0.05), display: true, animate: false)
        window.makeKeyAndOrderFront(nil)
        // Top-left origin, in points, so an editor can crop the recording to the window.
        let frame = window.frame
        let top = screen.frame.maxY - frame.maxY
        SmokeTest.say("WALKTHROUGH-SCREEN \(Int(screen.frame.width)) \(Int(screen.frame.height)) window \(Int(frame.minX)) \(Int(top)) \(Int(frame.width)) \(Int(frame.height))")
    }

    static func hideFindBar() {
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.hideFindInterface.rawValue
        NSApp.sendAction(#selector(NSResponder.performTextFinderAction(_:)), to: nil, from: item)
    }

    /// Settings is the only other titled window the tour opens; its title is the pane's name.
    static func closeSettings() {
        for window in NSApp.windows where window.isVisible && window.styleMask.contains(.titled)
            && !(window.windowController is BrowserWindowController) {
            window.close()
        }
    }
}
#endif
