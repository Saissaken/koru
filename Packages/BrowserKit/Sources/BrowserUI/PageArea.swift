import AppKit
import BrowserCore

/// The page area: one card, or two side by side in a split view with a gap you can drag.
/// Frames are set by hand in `layout()` so dragging the gap is cheap.
@MainActor
final class PageArea: NSView {
    static let gap: CGFloat = 8
    static let cornerRadius: CGFloat = 10

    let cards = [NSView(), NSView()]
    /// The left side's share of the width; nil shows one card.
    var splitFraction: Double? {
        didSet { if splitFraction != oldValue { needsLayout = true; window?.invalidateCursorRects(for: self) } }
    }
    /// Rounded corners for the single card (the sidebar is shown). Split cards are always rounded.
    var roundsSingleCard = true { didSet { styleCards() } }
    /// Which card holds the selected tab, for its slightly stronger border.
    var focusedCard = 0 { didSet { styleCards() } }
    /// Called while the gap is dragged, with the new fraction.
    var onResize: (@MainActor (Double) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for card in cards {
            card.wantsLayer = true
            card.layer?.masksToBounds = true
            card.layer?.cornerCurve = .continuous
            addSubview(card)
        }
        styleCards()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var isSplit: Bool { splitFraction != nil }

    override func layout() {
        super.layout()
        guard let fraction = splitFraction else {
            cards[0].frame = bounds
            cards[1].isHidden = true
            return
        }
        cards[1].isHidden = false
        let leftWidth = ((bounds.width - Self.gap) * fraction).rounded()
        cards[0].frame = NSRect(x: 0, y: 0, width: leftWidth, height: bounds.height)
        cards[1].frame = NSRect(x: leftWidth + Self.gap, y: 0, width: max(bounds.width - leftWidth - Self.gap, 0), height: bounds.height)
        styleCards()
    }

    private var gapRect: NSRect {
        guard isSplit else { return .zero }
        return NSRect(x: cards[0].frame.maxX, y: 0, width: Self.gap, height: bounds.height)
    }

    override func resetCursorRects() {
        if isSplit { addCursorRect(gapRect, cursor: .resizeLeftRight) }
    }

    override func mouseDown(with event: NSEvent) {
        guard isSplit, gapRect.contains(convert(event.locationInWindow, from: nil)) else { return super.mouseDown(with: event) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard isSplit, bounds.width > Self.gap else { return }
        let x = convert(event.locationInWindow, from: nil).x - Self.gap / 2
        onResize?(Double(x / (bounds.width - Self.gap)))
    }

    /// Double-clicking the gap puts it back in the middle.
    override func mouseUp(with event: NSEvent) {
        if isSplit, event.clickCount == 2, gapRect.contains(convert(event.locationInWindow, from: nil)) { onResize?(0.5) }
    }

    /// The card under a point in window coordinates, if any.
    func card(at locationInWindow: NSPoint) -> Int? {
        let point = convert(locationInWindow, from: nil)
        return cards.indices.first { !cards[$0].isHidden && cards[$0].frame.contains(point) }
    }

    private func styleCards() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            for (index, card) in cards.enumerated() {
                let rounded = isSplit || roundsSingleCard
                card.layer?.cornerRadius = rounded ? Self.cornerRadius : 0
                card.layer?.borderWidth = rounded ? (isSplit && index == focusedCard ? 1 : 0.5) : 0
                let color = isSplit && index == focusedCard
                    ? NSColor.controlAccentColor.withAlphaComponent(0.6)
                    : NSColor.separatorColor
                card.layer?.borderColor = color.cgColor
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        styleCards()
    }
}
