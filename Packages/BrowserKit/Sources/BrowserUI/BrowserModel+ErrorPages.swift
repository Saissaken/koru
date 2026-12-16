import BrowserCore
import Foundation

/// The buttons of Koru's error pages besides Try Again. Each runs a command, like the command bar.
extension BrowserModel {
    /// Runs the command of a clicked error-page button, only for the tab on screen.
    func connectErrorPages(_ session: ProfileSession) {
        session.onErrorAction = { [weak self] action, tab in
            guard let self, tabs.selectedID == tab,
                  let invocation = action.invocation(searchEngine: settings.searchEngine) else { return }
            perform(invocation)
        }
    }
}
