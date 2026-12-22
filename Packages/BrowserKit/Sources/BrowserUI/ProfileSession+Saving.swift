import BrowserCore
import Foundation
import WebEngine

/// Saving the profile's tabs, closed tabs and each tab's history, a moment after they change.
extension ProfileSession {
    /// Encodes what changed and hands it to the background writer. `capturingAll` reads every
    /// awake page's history, not just the ones that changed (scrolling alone doesn't report a change):
    /// for quitting, followed by `BackgroundFileWriter.flush()`.
    func saveNow(capturingAll: Bool = false) {
        saveTask?.cancel()
        guard !isEphemeral else { return }
        if let data = try? sessionStore.encode(tabsWithLiveTitles) { writer.write(data, to: sessionStore.url) }
        for id in capturingAll ? Set(pages.keys) : changedPages {
            if let page = pages[id] { tabHistories.capture(page.sessionState, for: id) }
        }
        changedPages = []
        if recentlyClosedChanged, let data = try? recentlyClosedStore.encode(recentlyClosed) {
            writer.write(data, to: recentlyClosedStore.url)
            recentlyClosedChanged = false
        }
        tabHistories.save(keeping: Set(tabs.tabs.map(\.id)).union(recentlyClosed.ids).union(tabArchive.tabs.map(\.id)))
        visits.saveIfPending()
    }

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Stops every save of this profile, queued ones too. Used before its folder is deleted.
    func cancelSave() {
        saveTask?.cancel()
        visits.cancel()
        writer.discard(under: directory)
    }
}
