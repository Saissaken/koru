import AppKit
import BrowserCore
import WebKit

/// The web view of a page. Tells its page when it goes on or off screen, adds Open Link Beside
/// to the right-click menu of a link, and makes that menu's Copy Link copy the clean address.
final class PageWebView: WKWebView {
    var onWindowChange: (() -> Void)?
    weak var page: PageController?

    /// WebKit's own item for links; Open Link Beside goes right after it.
    private static let openLinkInNewWindow = "WKMenuItemIdentifierOpenLinkInNewWindow"
    /// WebKit's own Copy Link item.
    private static let copyLink = "WKMenuItemIdentifierCopyLink"

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?()
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        guard let page, let link = page.menuLink,
              let scheme = link.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
        cleanCopyLink(in: menu, link: link, page: page)
        guard page.onOpenLinkBeside != nil,
              let index = menu.items.firstIndex(where: { $0.identifier?.rawValue == Self.openLinkInNewWindow }) else { return }
        let item = NSMenuItem(title: String(localized: "Open Link Beside"), action: #selector(openLinkBeside(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = link
        menu.insertItem(item, at: index + 1)
    }

    /// Copy Link copies the address without its tracking parameters, unless the link's site is
    /// set to keep them (`site.cleanLinks`). WebKit's own action stays when nothing comes off.
    private func cleanCopyLink(in menu: NSMenu, link: URL, page: PageController) {
        guard let item = menu.items.first(where: { $0.identifier?.rawValue == Self.copyLink }),
              let clean = LinkTracking.stripped(link, decision: { page.siteDecision?(.cleanLinks, $0) ?? .ask }) else { return }
        item.target = self
        item.action = #selector(copyCleanLink(_:))
        item.representedObject = clean
    }

    @objc private func copyCleanLink(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
        pasteboard.setString(url.absoluteString, forType: .string)
    }

    @objc private func openLinkBeside(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        page?.onOpenLinkBeside?(url)
    }
}
