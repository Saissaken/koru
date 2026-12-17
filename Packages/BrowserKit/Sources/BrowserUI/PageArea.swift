import AppKit
import BrowserCore
import QuartzCore

/// The page area: one card, or two to four side by side in a split view, with gaps you can drag.
/// Frames are set by hand in `layout()` so dragging a gap is cheap. Cards go in reading order:
/// the first is on the right in a right-to-left language, so positions are worked out from the
/// start of the line and put on screen with `onScreen(_:)`.
@MainActor
final class PageArea: NSView {
    static let gap: CGFloat = 8
    static let cornerRadius = CornerRadius.page
    /// The curve of the sidebar sliding in and out, which the corners follow.
    static let slideTiming = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)

    /// How far into a card's side a tab dragged from the sidebar adds it to the split there.
    static let dropEdge: CGFloat = 120

    let cards = (0..<TabSplit.maxTabs).map { _ in NSView() }
    /// Each card's share of the width, in reading order; nil shows one card. Change it with
    /// `setSplitWidths(_:animated:)` to slide the cards.
    private(set) var splitWidths: [Double]? {
        didSet { if splitWidths != oldValue { needsLayout = true; window?.invalidateCursorRects(for: self) } }
    }
    /// A grip in each gap, shown while the pointer is over it or the gap is dragged.
    private let grips = (1..<TabSplit.maxTabs).map { _ in DividerGrip() }
    /// The gap under the pointer: 1 is between the first two cards.
    private var hoveredDivider: Int? { didSet { if hoveredDivider != oldValue { showGrips() } } }
    private var gapTracking: [NSTrackingArea] = []
    /// Where a tab dragged from the sidebar would land, over the page.
    private let dropHint = DropHint()
    /// The gap being dragged: 1 is between the first two cards.
    private var draggedDivider: Int?
    /// Rounded corners for the single card (the sidebar is shown). Split cards are always rounded.
    /// Change it with `setRoundsSingleCard(_:duration:)` to round or square the corners in step with the sidebar.
    private(set) var roundsSingleCard = true { didSet { styleCards(duration: cornerDuration) } }
    private var cornerDuration: TimeInterval = 0
    /// Which card holds the selected tab, for its slightly stronger border.
    var focusedCard = 0 { didSet { styleCards() } }
    /// Cards showing a page served from this Mac in developer mode: they get a colored border.
    var developerCards: Set<Int> = [] { didSet { if developerCards != oldValue { styleCards() } } }
    /// Called while a gap is dragged, with the gap (1 is the first) and its place across the page, 0 to 1.
    var onResize: (@MainActor (Int, Double) -> Void)?
    /// Called when a gap is double-clicked: every card the same width.
    var onEqualize: (@MainActor () -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for card in cards {
            card.wantsLayer = true
            card.layer?.masksToBounds = true
            card.layer?.cornerCurve = .continuous
            addSubview(card)
        }
        for grip in grips {
            grip.alphaValue = 0
            addSubview(grip)
        }
        dropHint.isHidden = true
        addSubview(dropHint)
        styleCards()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var isSplit: Bool { splitWidths != nil }
    private var shownCount: Int { splitWidths?.count ?? 1 }
    /// The width the cards share once the gaps are taken out.
    private var cardsWidth: CGFloat { max(bounds.width - Self.gap * CGFloat(shownCount - 1), 0) }

    /// Rounds or squares the single card's corners over `duration`, the sidebar's slide, so they
    /// change with it instead of before or after.
    func setRoundsSingleCard(_ rounds: Bool, duration: TimeInterval) {
        guard rounds != roundsSingleCard else { return }
        cornerDuration = duration
        roundsSingleCard = rounds
        cornerDuration = 0
    }

    /// Sets each card's share of the width. With `animated`, the same number of cards and no gap
    /// being dragged, the cards slide to their new widths in `Motion.quick`'s time (none with Reduce Motion).
    func setSplitWidths(_ widths: [Double]?, animated: Bool) {
        guard widths != splitWidths else { return }
        let slides = animated && draggedDivider == nil && widths?.count == splitWidths?.count && Motion.appKitQuickDuration > 0
        splitWidths = widths
        guard slides else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Motion.appKitQuickDuration
            context.timingFunction = Self.slideTiming
            context.allowsImplicitAnimation = true
            layoutSubtreeIfNeeded()
        }
    }

    override func layout() {
        super.layout()
        defer { placeGrips() }
        guard let widths = splitWidths else {
            cards[0].frame = bounds
            for card in cards.dropFirst() { card.isHidden = true }
            return
        }
        var x: CGFloat = 0
        for (index, card) in cards.enumerated() {
            card.isHidden = index >= widths.count
            guard index < widths.count else { continue }
            let isLast = index == widths.count - 1
            let width = isLast ? max(bounds.width - x, 0) : (cardsWidth * widths[index]).rounded()
            card.frame = onScreen(NSRect(x: x, y: 0, width: width, height: bounds.height))
            x += width + Self.gap
        }
        styleCards()
    }

    /// The gap before card `divider`, between it and the card before it.
    private func gapRect(_ divider: Int) -> NSRect {
        onScreen(NSRect(x: onScreen(cards[divider - 1].frame).maxX, y: 0, width: Self.gap, height: bounds.height))
    }

    /// Mirrors a rectangle in a right-to-left language: from reading order to the screen, or back.
    private func onScreen(_ rect: NSRect) -> NSRect {
        let x = readingDirection.screenStart(Double(rect.minX), length: Double(rect.width), width: Double(bounds.width))
        return NSRect(x: CGFloat(x), y: rect.minY, width: rect.width, height: rect.height)
    }

    /// How far a point is from the start of the line, in this view's coordinates.
    private func readingX(_ point: NSPoint) -> CGFloat {
        CGFloat(readingDirection.screenX(Double(point.x), width: Double(bounds.width)))
    }

    private func divider(at locationInWindow: NSPoint) -> Int? {
        guard isSplit else { return nil }
        let point = convert(locationInWindow, from: nil)
        return (1..<shownCount).first { gapRect($0).contains(point) }
    }

    override func resetCursorRects() {
        guard isSplit else { return }
        for divider in 1..<shownCount { addCursorRect(gapRect(divider), cursor: .resizeLeftRight) }
    }

    override func mouseDown(with event: NSEvent) {
        draggedDivider = divider(at: event.locationInWindow)
        if draggedDivider == nil { super.mouseDown(with: event) } else { showGrips() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let divider = draggedDivider, cardsWidth > 0 else { return super.mouseDragged(with: event) }
        // The gap's middle, less the gaps before it, over the width the cards share.
        let x = readingX(convert(event.locationInWindow, from: nil)) - Self.gap * (CGFloat(divider) - 0.5)
        onResize?(divider, Double(x / cardsWidth))
    }

    /// Double-clicking a gap makes every card the same width.
    override func mouseUp(with event: NSEvent) {
        defer {
            draggedDivider = nil
            hoveredDivider = divider(at: event.locationInWindow)
            showGrips()
        }
        guard draggedDivider != nil else { return super.mouseUp(with: event) }
        if event.clickCount == 2 { onEqualize?() }
    }

    // MARK: Grips in the gaps

    /// Centers each grip in its gap; hides the ones without a gap.
    private func placeGrips() {
        for (index, grip) in grips.enumerated() {
            let divider = index + 1
            guard isSplit, divider < shownCount else {
                grip.isHidden = true
                continue
            }
            let gap = gapRect(divider)
            let height = min(DividerGrip.length, bounds.height / 3)
            grip.isHidden = false
            grip.frame = NSRect(x: gap.midX - DividerGrip.thickness / 2, y: (bounds.height - height) / 2,
                                width: DividerGrip.thickness, height: height)
        }
        updateGapTracking()
    }

    /// Fades in the grip of the gap under the pointer, or of the gap being dragged; fades out the others.
    private func showGrips() {
        let shown = draggedDivider ?? hoveredDivider
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Motion.appKitFadeDuration
            for (index, grip) in grips.enumerated() {
                grip.animator().alphaValue = index + 1 == shown ? 1 : 0
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        updateGapTracking()
    }

    /// One tracking area per gap, so hovering a gap shows its grip without following every move of
    /// the pointer. Rebuilt when the gaps move; the hovered gap is then read from where the pointer is.
    private func updateGapTracking() {
        let rects = isSplit ? (1..<shownCount).map(gapRect) : []
        guard rects != gapTracking.map(\.rect) else { return }
        for area in gapTracking { removeTrackingArea(area) }
        gapTracking = rects.enumerated().map { index, rect in
            let area = NSTrackingArea(rect: rect, options: [.mouseEnteredAndExited, .activeInKeyWindow],
                                      owner: self, userInfo: ["divider": index + 1])
            addTrackingArea(area)
            return area
        }
        if draggedDivider == nil {
            hoveredDivider = window.flatMap { $0.isKeyWindow ? divider(at: $0.mouseLocationOutsideOfEventStream) : nil }
        }
    }

    override func mouseEntered(with event: NSEvent) {
        guard let divider = event.trackingArea?.userInfo?["divider"] as? Int else { return super.mouseEntered(with: event) }
        hoveredDivider = divider
    }

    override func mouseExited(with event: NSEvent) {
        guard let divider = event.trackingArea?.userInfo?["divider"] as? Int else { return super.mouseExited(with: event) }
        if hoveredDivider == divider { hoveredDivider = nil }
    }

    // MARK: Dropping a tab on the page's edge

    /// Where a tab dropped at `point` (in this view's coordinates) goes among the cards on screen:
    /// 0 is the leading edge. Nil away from the edges.
    func dropIndex(at point: NSPoint) -> Int? {
        guard bounds.insetBy(dx: -Self.gap, dy: 0).contains(point) else { return nil }
        let x = readingX(point)
        for (index, card) in cards.prefix(shownCount).enumerated() {
            let frame = onScreen(card.frame)
            let edge = min(Self.dropEdge, frame.width / 3)
            if x < frame.minX + edge, x >= frame.minX - Self.gap { return index }
            if x > frame.maxX - edge, x <= frame.maxX + Self.gap { return index + 1 }
        }
        return nil
    }

    /// Shows, about as wide as it will be, where a dropped tab would go; nil hides it.
    func showDropHint(at index: Int?) {
        guard let index else {
            dropHint.isHidden = true
            return
        }
        let count = CGFloat(shownCount + 1)
        let width = max((bounds.width - Self.gap * (count - 1)) / count, 0)
        let x: CGFloat = switch index {
        case 0: 0
        case shownCount...: bounds.width - width
        default: onScreen(cards[index].frame).minX - Self.gap / 2 - width / 2
        }
        dropHint.frame = onScreen(NSRect(x: min(max(x, 0), bounds.width - width), y: 0, width: width, height: bounds.height))
        if dropHint.isHidden {
            dropHint.alphaValue = 0
            dropHint.isHidden = false
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Motion.appKitDuration
                dropHint.animator().alphaValue = 1
            }
        }
    }

    /// The card under a point in window coordinates, if any.
    func card(at locationInWindow: NSPoint) -> Int? {
        let point = convert(locationInWindow, from: nil)
        return cards.indices.first { !cards[$0].isHidden && cards[$0].frame.contains(point) }
    }

    private func styleCards(duration: TimeInterval = 0) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            dropHint.style()
            for (index, card) in cards.enumerated() {
                guard let layer = card.layer else { continue }
                let rounded = isSplit || roundsSingleCard
                animate(\.cornerRadius, "cornerRadius", to: rounded ? Self.cornerRadius : 0, on: layer, duration: duration)
                let developer = developerCards.contains(index)
                let width: CGFloat = developer ? 2 : rounded ? (isSplit && index == focusedCard ? 1 : 0.5) : 0
                animate(\.borderWidth, "borderWidth", to: width, on: layer, duration: duration)
                let color = developer ? NSColor.systemOrange
                    : isSplit && index == focusedCard ? NSColor.controlAccentColor.withAlphaComponent(0.6)
                    : NSColor.separatorColor
                card.layer?.borderColor = color.cgColor
            }
        }
    }

    /// Sets a layer's value, animating from what's on screen when `duration` is above 0.
    private func animate(
        _ property: ReferenceWritableKeyPath<CALayer, CGFloat>, _ keyPath: String, to value: CGFloat, on layer: CALayer, duration: TimeInterval
    ) {
        guard layer[keyPath: property] != value else { return }
        if duration > 0 {
            let animation = CABasicAnimation(keyPath: keyPath)
            animation.fromValue = (layer.presentation() ?? layer)[keyPath: property]
            animation.toValue = value
            animation.duration = duration
            animation.timingFunction = Self.slideTiming
            layer.add(animation, forKey: keyPath)
        }
        layer[keyPath: property] = value
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        styleCards()
    }
}

/// The small rounded bar in a gap between split cards that shows it can be dragged. Clicks pass
/// through to the gap.
@MainActor
private final class DividerGrip: NSView {
    static let thickness: CGFloat = 4
    static let length: CGFloat = 36

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = Self.thickness / 2
        layer?.cornerCurve = .continuous
        style()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func style() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.tertiaryLabelColor.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        style()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The tinted area over the page that shows where a dragged tab would go. Clicks pass through.
@MainActor
private final class DropHint: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = PageArea.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 2
        style()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func style() {
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
        layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.7).cgColor
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
