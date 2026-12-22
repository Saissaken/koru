import BrowserCore
import FeatureKit
import Foundation
import WebEngine
import WebKit

/// The scripts and rules the profile's pages get: Koru's own and each feature's.
extension ProfileSession {
    /// Rebuilds the profile's scripts and rules from the features that are on. Applies from the next page load.
    /// Emptying and filling happen in one step with no suspension, so no page is made in between.
    func install(_ features: [any BrowserFeature]) {
        userContentController.removeAllUserScripts()
        userContentController.removeAllContentRuleLists()
        userContentController.removeAllScriptMessageHandlers()
        // Koru's own bridges (notifications, console) go back first, then each feature's.
        notifications.installHandler(in: userContentController)
        console.installHandler(in: userContentController)
        let own = { (name: String) in !PageScriptSkips.skipsOwn(name) }
        if own("notifications") { userContentController.addUserScript(NotificationBridge.userScript) }
        if own("console") { userContentController.addUserScript(ConsoleBridge.userScript) }
        for feature in features where !PageScriptSkips.skips(feature.id) { feature.install(in: FeaturePageContent(userContentController)) }
        if own("agent") { PageController.installAgentTools(in: userContentController) }
        if own("signals") { PageController.installPageSignals(in: userContentController) }
        PageController.installErrorActions(in: userContentController)
        if own("popups") { PageController.installPopUpWatch(in: userContentController) }
        if own("passkeys") { PageController.installPasskeyFallback(in: userContentController) }
    }

    /// Makes the awake pages `needsRemaking` picks again, through `configurePage`, so they take what
    /// features set on new pages, like the extension controller. Busy pages and agents' pages are left alone.
    func remakePages(where needsRemaking: (WKWebView) -> Bool) async {
        let candidates = pages.filter { !$0.value.runsWhileHidden && needsRemaking($0.value.webView) }.map(\.key)
        let busy = await busyTabs(among: candidates)
        let ids = candidates.filter { !busy.contains($0) }
        guard !ids.isEmpty else { return }
        let onScreen = tabs.visibleInEveryWindow
        // Like sleeping and waking: the Back list and the tab's own storage come back.
        await sleep(ids, sparingOnScreen: false, keepingCopies: false)
        let shown = ids.filter { onScreen.contains($0) && pages[$0] == nil }
        for id in shown { _ = page(for: id) }
        // The window swaps in a page when the tabs change: tell it the ones on screen are new.
        if !shown.isEmpty { editTabs { _ in } }
    }

    /// Scripts features installed, not counting Koru's own notifications and console scripts or the one agents' page tools use.
    var installedScriptCount: Int {
        let own: Set<String> = [NotificationBridge.userScript.source, ConsoleBridge.userScript.source]
        return userContentController.userScripts.filter {
            !own.contains($0.source) && !PageController.isAgentScript($0) && !PageController.isPageSignalScript($0)
                && !PageController.isPopUpWatchScript($0) && !PageController.isPasskeyFallbackScript($0)
                && !$0.source.contains(SessionStorageSnapshot.restoreMarker)
        }.count
    }
}
