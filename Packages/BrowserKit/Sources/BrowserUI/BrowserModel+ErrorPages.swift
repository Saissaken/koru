import BrowserCore
import Foundation

/// The buttons of Koru's error pages besides Try Again. Each runs a command, like the command bar.
/// Also the toast for a page on screen that reloaded after its web process ended.
extension BrowserModel {
    /// Runs the command of a clicked error-page button, only for the tab on screen, and says when
    /// a page on screen came back after a crash.
    func connectErrorPages(_ session: ProfileSession) {
        session.onErrorAction = { [weak self] action, tab in
            guard let self, tabs.selectedID == tab,
                  let invocation = action.invocation(searchEngine: settings.searchEngine) else { return }
            perform(invocation)
        }
        // A page that crashed used to come back without a word: the person saw it blink and lose its state.
        session.onReloadAfterCrash = { [weak self] _ in
            self?.showToast(String(localized: "Page reloaded after it stopped working"), symbol: "arrow.clockwise")
        }
    }
}
