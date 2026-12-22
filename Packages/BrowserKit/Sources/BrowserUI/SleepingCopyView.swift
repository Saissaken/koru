import AppKit
import BrowserCore
import PDFKit
import WebKit

/// The static copies over the cards on screen: one for each tab that woke up with a copy
/// (`SleepingCopies`), until a click, a key, `tabs.showLivePage` or the page going elsewhere.
@MainActor
final class SleepingCopyOverlays {
    private var views = [SleepingCopyView?](repeating: nil, count: TabSplit.maxTabs)

    /// `ids` are the tabs on screen, one a card. `focused`: the card that gets the keyboard when a
    /// copy appears there.
    func show(_ ids: [Tab.ID?], in cards: [NSView], focused: Int?, shown content: WindowContent) {
        let session = content.session
        for index in views.indices {
            let id = index < ids.count ? ids[index] : nil
            var copy = id.flatMap { session.sleepingCopies.shown[$0] }
            if let id, let shown = copy, !shown.matches(content.state(of: id)?.url) {
                // The page went elsewhere, like a sign-in page: the copy is out of date.
                session.sleepingCopies.showLivePage(id)
                copy = nil
            }
            if let view = views[index], view.copy == copy, view.superview === cards[index] { continue }
            if let old = views[index] { remove(old) }
            views[index] = nil
            guard let id, let copy, index < cards.count else { continue }
            let view = SleepingCopyView(copy: copy)
            view.onWake = { [weak session] in session?.sleepingCopies.showLivePage(id) }
            view.frame = cards[index].bounds
            view.autoresizingMask = [.width, .height]
            cards[index].addSubview(view)
            views[index] = view
            if index == focused { view.window?.makeFirstResponder(view.pdfView) }
        }
    }

    /// Takes a copy away; when it had the keyboard, the live page gets it.
    private func remove(_ view: SleepingCopyView) {
        let window = view.window
        let hadKeyboard = window?.firstResponder === view.pdfView
        let card = view.superview
        view.removeFromSuperview()
        if hadKeyboard, let webView = card?.subviews.first(where: { $0 is WKWebView }) { window?.makeFirstResponder(webView) }
    }
}

/// A sleeping tab's copy: the whole page as a PDF that scrolls like the page, with a hint on top.
@MainActor
final class SleepingCopyView: NSView {
    let copy: SleepingCopy
    let pdfView = CopyPDFView()
    var onWake: (() -> Void)? {
        get { pdfView.onWake }
        set { pdfView.onWake = newValue }
    }

    init(copy: SleepingCopy) {
        self.copy = copy
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.cgColor
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = false
        pdfView.backgroundColor = .white
        pdfView.frame = bounds
        pdfView.autoresizingMask = [.width, .height]
        addSubview(pdfView)
        addHint()
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(String(localized: "Sleeping copy of the page. Press a key to show the live page."))
        load()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func addHint() {
        let hint = NSTextField(labelWithString: String(localized: "Sleeping copy · click or press a key for the live page"))
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        hint.textColor = .secondaryLabelColor
        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.translatesAutoresizingMaskIntoConstraints = false
        hint.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(hint)
        addSubview(background)
        NSLayoutConstraint.activate([
            hint.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 10),
            hint.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -10),
            hint.topAnchor.constraint(equalTo: background.topAnchor, constant: 3),
            hint.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -3),
            background.centerXAnchor.constraint(equalTo: centerXAnchor),
            background.topAnchor.constraint(equalTo: topAnchor, constant: 8),
        ])
    }

    /// Read off the main thread, then opened where the page was scrolled.
    private func load() {
        let file = copy.file
        Task { [weak self] in
            let data = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: file) }.value
            guard let self, let data, let document = PDFDocument(data: data), let page = document.page(at: 0) else { return }
            pdfView.document = document
            let height = Double(page.bounds(for: .mediaBox).height)
            pdfView.layoutDocumentView()
            pdfView.go(to: PDFDestination(page: page, at: CGPoint(x: 0, y: copy.top(inPageOfHeight: height))))
        }
    }
}

/// Scrolls with the trackpad, the scroll bars and the keys that scroll; any other click or key wakes the page.
@MainActor
final class CopyPDFView: PDFView {
    var onWake: (() -> Void)?

    /// Arrows, space, Page Up, Page Down, Home and End.
    private static let scrollKeys: Set<UInt16> = [123, 124, 125, 126, 49, 116, 121, 115, 119]

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) { onWake?() }
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}

    override func keyDown(with event: NSEvent) {
        if Self.scrollKeys.contains(event.keyCode), event.modifierFlags.isDisjoint(with: [.command, .control, .option]) {
            super.keyDown(with: event)
        } else {
            onWake?()
        }
    }
}
