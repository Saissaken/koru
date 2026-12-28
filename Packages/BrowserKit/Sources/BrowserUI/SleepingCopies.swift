import BrowserCore
import Foundation
import Observation
import WebEngine

/// One profile's static copies of sleeping tabs (`SleepingCopy`): a PDF a tab, in the caches
/// folder, taken after the tab went to sleep, one at a time, so hibernation never waits for it.
/// A private window keeps none.
@MainActor
@Observable
final class SleepingCopies {
    /// Copies on screen, over the page reloading behind them, until a click, a key or `tabs.showLivePage`.
    private(set) var shown: [Tab.ID: SleepingCopy] = [:]
    /// Copies of tabs that are asleep now.
    @ObservationIgnored private var saved: [Tab.ID: SleepingCopy] = [:]
    @ObservationIgnored private let folder: URL?
    /// Pages that just went to sleep, kept alive until their copy is taken.
    @ObservationIgnored private var waiting: [(id: Tab.ID, page: PageController)] = []
    @ObservationIgnored private var isTaking = false
    /// Whether a tab is still open and asleep, so a copy that finishes late isn't kept for nothing.
    @ObservationIgnored var isAsleep: @MainActor (Tab.ID) -> Bool = { _ in false }

    init(profileID: Profile.ID, isEphemeral: Bool) {
        guard !isEphemeral, let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            folder = nil
            return
        }
        let folder = SleepingCopy.folder(inCaches: caches, profile: profileID)
        self.folder = folder
        // Copies from an earlier launch belong to pages that are gone.
        Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: folder) }
    }

    /// Deletes a deleted profile's copies. Its session never opens again, and only an opening
    /// session clears the copies of an earlier launch, so they would stay on disk (DATA2-1).
    static func removeCopies(of profileID: Profile.ID) {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        try? FileManager.default.removeItem(at: SleepingCopy.folder(inCaches: caches, profile: profileID))
    }

    /// Takes a copy of a page that just went to sleep, after the ones already waiting.
    func take(_ page: PageController, for id: Tab.ID) {
        // While a copy is being taken, its page is still first in line: it doesn't count.
        guard folder != nil, waiting.count - (isTaking ? 1 : 0) < SleepingCopy.maxWaiting else { return }
        // The tab is asleep: what this page does from now on is no longer the tab's.
        page.onStateChange = nil
        page.onBackgroundTermination = nil
        waiting.append((id, page))
        guard !isTaking else { return }
        isTaking = true
        Task { await takeWaiting() }
    }

    private func takeWaiting() async {
        while !waiting.isEmpty {
            await takeCopy(of: waiting[0].id, from: waiting[0].page)
            // The page's web view goes away here (only appends happen meanwhile, so it's still first).
            FlowTrace.hibernation.measure("copy page release") { _ = waiting.removeFirst() }
        }
        isTaking = false
    }

    private func takeCopy(of id: Tab.ID, from page: PageController) async {
        guard isAsleep(id), let folder,
              let copy = await FlowTrace.hibernation.measureWait("copy (wall)", { await page.staticCopy() }), isAsleep(id) else { return }
        let file = folder.appendingPathComponent(SleepingCopy.fileName(for: id))
        let pdf = copy.pdf
        let written = await Task.detached(priority: .utility) { () -> Bool in
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return (try? pdf.write(to: file, options: .atomic)) != nil
        }.value
        if written, isAsleep(id) {
            saved[id] = SleepingCopy(url: copy.url, scrollFraction: copy.scrollFraction, file: file)
        } else if written {
            Self.delete(file)
        }
    }

    /// Whether a sleeping tab has its copy. For the smoke test.
    func hasCopy(_ id: Tab.ID) -> Bool { saved[id] != nil }

    /// The tab woke up. On screen, its copy shows until the live page is wanted; off screen (an
    /// agent or a command woke it), the copy is dropped.
    func wake(_ id: Tab.ID, onScreen: Bool) {
        guard let copy = saved.removeValue(forKey: id) else { return }
        if onScreen { shown[id] = copy } else { Self.delete(copy.file) }
    }

    /// The live page shows instead of the copy.
    func showLivePage(_ id: Tab.ID) {
        guard let copy = shown.removeValue(forKey: id) else { return }
        Self.delete(copy.file)
    }

    /// The tab closed or its page went away.
    func forget(_ id: Tab.ID) {
        showLivePage(id)
        if let copy = saved.removeValue(forKey: id) { Self.delete(copy.file) }
    }

    private static func delete(_ file: URL) {
        Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: file) }
    }
}
