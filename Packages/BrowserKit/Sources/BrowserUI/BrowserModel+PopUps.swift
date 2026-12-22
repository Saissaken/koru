import BrowserCore
import Foundation

/// "Pop-up blocked": what the page on screen tried to open without a click, and opening it anyway.
extension BrowserModel {
    /// The tab on screen's blocked pop-ups, newest first, for the icon by the address.
    public var blockedPopUps: [URL] {
        tabs.selectedID.map { session.blockedPopUps.blocked(in: $0) } ?? []
    }

    /// `permissions.openBlockedPopUp`: opens one in a new tab, the newest by default. The new tab
    /// has no `window.opener`, so a sign-in window may need the site's pop-ups allowed and a retry.
    func openBlockedPopUp(_ invocation: CommandInvocation) throws -> CommandResult {
        guard let tab = tabs.selectedID else { throw CommandError.unavailable("No pop-up was blocked in this tab.") }
        var wanted: URL?
        if let text = invocation.string("url"), !text.isEmpty {
            guard let url = URL(string: text) else { throw CommandError.invalidValue("url", text) }
            wanted = url
        }
        guard let url = session.takeBlockedPopUp(wanted, in: tab) else {
            throw CommandError.unavailable("No pop-up was blocked in this tab.")
        }
        openInNewTab(url)
        return CommandResult("Opened the pop-up.")
    }

    /// ⌘T entries for `permissions.openBlockedPopUp`, one per blocked pop-up.
    var blockedPopUpChoices: [CommandChoice] {
        blockedPopUps.map { url in
            let place = AddressDisplay.text(for: url)
            return CommandChoice(.string(url.absoluteString), title: String(localized: "Open Pop-up \(place)"), keywords: [url.host ?? place])
        }
    }
}
