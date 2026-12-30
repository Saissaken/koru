#if DEBUG
import AppKit
import BrowserCore
import SwiftUI

/// The sidebar's content never needs more room than the sidebar has, at rest or while a swipe
/// slides another profile in. When one part does, all of it moves past the window's edges: under
/// the window buttons, over the page, or with the address and the profiles off screen.
extension SmokeTest {
    static func checkSidebarFits(model: BrowserModel) async throws {
        guard let window = model.frontWindow else { return try expect(false, "a window for the sidebar") }
        let start = model.activeProfile.id
        let before = Set(model.profiles.profiles.map(\.id))
        addImportedProfiles(to: model, count: 14)
        let swipe = ProfileSwipe()
        // A window the long lists don't fit in, with room for the cards at the bottom.
        let height = 800.0
        func needed(_ width: Double) -> CGSize {
            NSHostingController(rootView: SidebarView(model: model, chrome: WindowChrome(), swipe: swipe, window: window))
                .sizeThatFits(in: CGSize(width: width, height: height))
        }
        for width in [BrowserSettings.sidebarWidths.lowerBound, BrowserSettings.defaultSidebarWidth, BrowserSettings.sidebarWidths.upperBound] {
            let size = needed(width)
            try expect(size.width <= width && size.height <= height, "the sidebar fits in \(Int(width))×\(Int(height)) with \(model.profiles.profiles.count) profiles (needs \(size))")
        }
        // The profile on screen is the last one; the one before it is long too.
        swipe.holdHalfway(model, step: -1)
        try expect(swipe.preview?.rows.isEmpty == false, "the profile sliding in shows its tabs")
        let width = BrowserSettings.defaultSidebarWidth
        let sliding = needed(width)
        try expect(sliding.width <= width && sliding.height <= height, "the sidebar fits while another profile slides in (needs \(sliding))")
        swipe.letGo()
        // The import's pinned tabs outlive Clean Up, folders and all.
        let kept = model.tabs.pinnedTabs
        try expect(kept.count == 40 && kept.contains { $0.folder != nil }, "an import from Arc keeps its pinned tabs above the line, in their folders")
        try await model.run(CommandInvocation(.tabsCleanUp))
        try expect(model.tabs.pinnedTabs.map(\.id) == kept.map(\.id) && model.unpinnedTabs.isEmpty, "Clean Up leaves every tab Arc had pinned")
        try await checkPinnedTabsUseFreeHeight(model: model, window: window)
        model.switchProfile(to: start)
        for id in model.profiles.profiles.map(\.id) where !before.contains(id) { await model.deleteProfile(id) }
    }

    /// Forty pinned tabs and none open: in a tall window every one shows, though they take more
    /// than half of it; in a short one their list scrolls and stays inside the window.
    private static func checkPinnedTabsUseFreeHeight(model: BrowserModel, window: WindowState) async throws {
        let width = BrowserSettings.defaultSidebarWidth
        for (height, fits) in [(2400.0, true), (800.0, false)] {
            let host = NSHostingView(rootView: SidebarView(model: model, chrome: WindowChrome(), swipe: ProfileSwipe(), window: window))
            let panel = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: .borderless, backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.contentView = host
            defer { panel.close() }
            // The height it measures comes back into the layout a moment later.
            for _ in 0..<10 {
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(50))
            }
            // Both lists are scroll views; the pinned one is on top.
            let lists = scrollViews(in: host).sorted { $0.convert($0.bounds, to: nil).maxY > $1.convert($1.bounds, to: nil).maxY }
            guard lists.count >= 2, let rows = lists[0].documentView else { return try expect(false, "the sidebar has its two lists (found \(lists.count))") }
            let shown = lists[0].frame.height
            try expect((rows.frame.height <= shown + 1) == fits,
                       "40 pinned tabs \(fits ? "all show" : "scroll") in a sidebar \(Int(height)) tall (rows \(rows.frame.height), room \(shown))")
        }
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        view.subviews.flatMap { child in ((child as? NSScrollView).map { [$0] } ?? []) + scrollViews(in: child) }
    }

    /// Profiles like the ones a big import from Arc makes: long names, folders and long lists of
    /// tabs. Leaves the last one on screen.
    static func addImportedProfiles(to model: BrowserModel, count: Int) {
        for number in 1...count {
            let pages = (1...60).compactMap { page -> ImportedPage? in
                guard let url = URL(string: "https://page\(page).example.com/\(number)") else { return nil }
                return ImportedPage(url: url, title: "Page \(page) with a long title that doesn't fit", folder: (10..<30).contains(page) ? ["Folder \(page / 10)"] : [])
            }
            let favorites = Array(pages.prefix(number.isMultiple(of: 2) ? 11 : 4))
            let space = ImportedSpace(name: "Imported space \(number)", pinned: Array(pages.prefix(40)), open: Array(pages.dropFirst(40)))
            let browser = ImportedBrowser(source: .arc, spaces: [space], profiles: [ImportedProfile(folder: "Default", name: "Default", favorites: favorites)])
            for planned in BrowserImport.plan(browser).profiles {
                let profile = Profile(name: planned.name, symbol: Profile.symbols[number % Profile.symbols.count])
                model.profileStore.add(profile, tabs: planned.tabs, library: planned.library)
            }
        }
    }
}
#endif
