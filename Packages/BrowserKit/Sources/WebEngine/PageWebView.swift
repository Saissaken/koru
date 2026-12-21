import AppKit
import WebKit

/// The web view of a page. Tells its page when it goes on or off screen, and adds Open Link
/// Beside to the right-click menu of a link.
final class PageWebView: WKWebView {
    var onWindowChange: (() -> Void)?
    weak var page: PageController?

    /// WebKit's own item for links; Open Link Beside goes right after it.
    private static let openLinkInNewWindow = "WKMenuItemIdentifierOpenLinkInNewWindow"

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?()
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        guard let page, page.onOpenLinkBeside != nil, let link = page.menuLink,
              let scheme = link.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let index = menu.items.firstIndex(where: { $0.identifier?.rawValue == Self.openLinkInNewWindow }) else { return }
        let item = NSMenuItem(title: String(localized: "Open Link Beside"), action: #selector(openLinkBeside(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = link
        menu.insertItem(item, at: index + 1)
    }

    @objc private func openLinkBeside(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        page?.onOpenLinkBeside?(url)
    }
}
