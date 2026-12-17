import AppKit

/// The sidebar's inner edge: drag it to make the sidebar wider or narrower, like Arc.
/// Double-click it to go back to the default width.
@MainActor
final class SidebarEdgeHandle: NSView {
    static let width: CGFloat = 8
    /// How much of the handle reaches over the page; the rest is on the sidebar's own margin.
    static let overPage: CGFloat = 2

    /// Gets the width the pointer asks for, in points.
    var onDrag: ((CGFloat) -> Void)?
    var onEnd: (() -> Void)?
    var onReset: (() -> Void)?
    /// The sidebar is on the left of the window, so dragging right makes it wider.
    var sidebarOnLeft = true

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onReset?() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let container = superview else { return }
        let x = container.convert(event.locationInWindow, from: nil).x
        onDrag?(sidebarOnLeft ? x : container.bounds.width - x)
    }

    override func mouseUp(with event: NSEvent) { onEnd?() }

    // The window's empty strip moves the window; this edge never does.
    override var mouseDownCanMoveWindow: Bool { false }

    override func accessibilityRole() -> NSAccessibility.Role? { .splitter }
    override func accessibilityLabel() -> String? { String(localized: "Sidebar Width") }
}
