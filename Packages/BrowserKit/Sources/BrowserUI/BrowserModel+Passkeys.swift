import BrowserCore
import Foundation

/// Passkeys can't work until Apple grants Koru its browser entitlement (PageController+Passkeys.swift).
/// When a site's request fails anyway, the person hears why instead of guessing.
extension BrowserModel {
    func connectPasskeyNotice(_ session: ProfileSession) {
        session.onPasskeyNotice = { [weak self] tab in
            // Only the tab on screen: a background tab's notice would explain nothing.
            guard let self, tabs.selectedID == tab else { return false }
            showToast(String(localized: "Passkeys and security keys don't work in Koru yet. Sign in with your password or another way the site offers."),
                      symbol: "person.badge.key")
            return true
        }
    }
}
