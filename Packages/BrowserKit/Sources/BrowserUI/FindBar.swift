import AppKit
import WebKit

/// The system find bar (`NSTextFinder`) for the page on screen. WKWebView is an
/// `NSTextFinderClient` on macOS, so WebKit does the searching and highlighting; this only gives
/// the bar a place at the top of the page card and pushes the page down while it shows.
/// (`isFindInteractionEnabled` and `UIFindInteraction` exist on iOS only.)
@MainActor
final class FindBar: NSObject {
    private let finder = NSTextFinder()
    private weak var card: NSView?
    /// The web view's top constraint in the card, moved down by the bar's height.
    private weak var pageTop: NSLayoutConstraint?
    /// Held strongly: `NSTextFinder.client` doesn't retain it.
    private var webView: WKWebView?
    private var barView: NSView?
    private var barVisible = false

    override init() {
        super.init()
        finder.isIncrementalSearchingEnabled = true
        finder.incrementalSearchingShouldDimContentView = false
        finder.findBarContainer = self
    }

    var isVisible: Bool { barVisible }

    /// The page the bar searches. A different page closes the bar first.
    func attach(_ webView: WKWebView?, in card: NSView?, top: NSLayoutConstraint?) {
        guard webView !== self.webView || card !== self.card else {
            pageTop = top
            update()
            return
        }
        if barVisible { finder.performAction(.hideFindInterface) }
        finder.noteClientStringWillChange()
        barView?.removeFromSuperview()
        self.webView = webView
        self.card = card
        pageTop?.constant = 0
        pageTop = top
        finder.client = webView
    }

    /// Runs one of the bar's actions: show, next, previous, hide.
    func perform(_ action: NSTextFinder.Action) {
        guard webView != nil else { return }
        finder.performAction(action)
    }

    /// Puts text in the bar's search field, through the find pasteboard like ⌘E does.
    func setSearchText(_ text: String) {
        let pasteboard = NSPasteboard(name: .find)
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func update() {
        guard let card, let barView, barVisible else {
            barView?.removeFromSuperview()
            pageTop?.constant = 0
            return
        }
        let height = barView.frame.height > 0 ? barView.frame.height : 28
        if barView.superview !== card {
            barView.removeFromSuperview()
            barView.translatesAutoresizingMaskIntoConstraints = true
            barView.autoresizingMask = [.width, .minYMargin]
            card.addSubview(barView, positioned: .above, relativeTo: nil)
        }
        barView.frame = NSRect(x: 0, y: card.bounds.height - height, width: card.bounds.width, height: height)
        pageTop?.constant = height
    }
}

extension FindBar: @preconcurrency NSTextFinderBarContainer {
    var findBarView: NSView? {
        get { barView }
        set {
            if newValue !== barView { barView?.removeFromSuperview() }
            barView = newValue
            update()
        }
    }

    var isFindBarVisible: Bool {
        get { barVisible }
        set {
            barVisible = newValue
            update()
            if !newValue, let webView { webView.window?.makeFirstResponder(webView) }
        }
    }

    func findBarViewDidChangeHeight() { update() }

    func contentView() -> NSView? { webView }
}
