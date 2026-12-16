import AppKit
import BrowserCore
import SwiftUI

/// Covers the page while `screenshot.capture` waits for the user: drag over an area, or hover
/// to highlight an element and click it. A small glass control picks Area, Element or Full Page;
/// Esc cancels. What's chosen goes to `BrowserModel.finishScreenshotPicker(viewRect:)`.
@MainActor
final class ScreenshotOverlay: NSView {
    private let model: BrowserModel
    private let control: NSHostingView<ScreenshotControl>
    /// The web view under the overlay.
    var target: @MainActor () -> NSView? = { nil }

    /// The picker's mode; nil while it's closed.
    var mode: ScreenshotMode? {
        didSet {
            guard mode != oldValue else { return }
            dragStart = nil
            dragRect = nil
            hovered = nil
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }

    private var dragStart: NSPoint?
    /// The area being dragged, in the overlay's coordinates.
    private var dragRect: NSRect?
    /// The element under the pointer, in the web view's coordinates.
    private var hovered: CGRect?
    /// Where the pointer is, in the web view's coordinates, while an element lookup is under way.
    private var pendingPoint: CGPoint?
    private var isLookingUp = false

    init(model: BrowserModel) {
        self.model = model
        control = NSHostingView(rootView: ScreenshotControl(model: model))
        super.init(frame: .zero)
        control.translatesAutoresizingMaskIntoConstraints = false
        addSubview(control)
        NSLayoutConstraint.activate([
            control.centerXAnchor.constraint(equalTo: centerXAnchor),
            control.topAnchor.constraint(equalTo: topAnchor, constant: 16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func resetCursorRects() {
        if mode == .area { addCursorRect(bounds, cursor: .crosshair) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard mode != nil else { return }
        var hole = dragRect
        if hole == nil, let hovered, let web = target() { hole = convert(hovered, from: web) }
        let shade = NSBezierPath(rect: bounds)
        if let hole {
            shade.appendRect(hole)
            shade.windingRule = .evenOdd
        }
        NSColor.black.withAlphaComponent(0.22).setFill()
        shade.fill()
        if let hole {
            let border = NSBezierPath(rect: hole.insetBy(dx: 0.5, dy: 0.5))
            border.lineWidth = 1
            NSColor.controlAccentColor.setStroke()
            border.stroke()
        }
    }

    // MARK: Pointer

    override func mouseDown(with event: NSEvent) {
        guard mode == .area else { return }
        dragStart = convert(event.locationInWindow, from: nil)
        dragRect = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard mode == .area, let start = dragStart else { return }
        let point = convert(event.locationInWindow, from: nil)
        dragRect = NSRect(x: min(start.x, point.x), y: min(start.y, point.y),
                          width: abs(point.x - start.x), height: abs(point.y - start.y)).intersection(bounds)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        switch mode {
        case .area:
            guard let start = dragStart, let web = target() else { return }
            dragStart = nil
            let from = web.convert(start, from: self)
            let to = web.convert(convert(event.locationInWindow, from: nil), from: self)
            guard let rect = ScreenshotGeometry.dragRect(fromX: from.x, fromY: from.y, toX: to.x, toY: to.y,
                                                         viewWidth: web.bounds.width, viewHeight: web.bounds.height) else {
                dragRect = nil
                needsDisplay = true
                return
            }
            model.finishScreenshotPicker(viewRect: CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height))
        case .element:
            if let hovered { model.finishScreenshotPicker(viewRect: hovered) } else { NSSound.beep() }
        case .page, nil:
            break
        }
    }

    override func mouseMoved(with event: NSEvent) {
        guard mode == .element, let web = target() else { return }
        let point = web.convert(event.locationInWindow, from: nil)
        guard web.bounds.contains(point) else { return }
        pendingPoint = point
        lookUpElement()
    }

    override func mouseExited(with event: NSEvent) {
        guard mode == .element else { return }
        pendingPoint = nil
        hovered = nil
        needsDisplay = true
    }

    /// Asks the page for the element under the pointer; one question at a time, always the latest point.
    private func lookUpElement() {
        guard !isLookingUp, let point = pendingPoint else { return }
        pendingPoint = nil
        isLookingUp = true
        Task { [weak self] in
            guard let self else { return }
            let rect = await self.model.screenshotElementRect(at: point)
            self.isLookingUp = false
            if self.mode == .element {
                self.hovered = rect
                self.needsDisplay = true
            }
            self.lookUpElement()
        }
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { model.cancelScreenshotPicker() } else { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { model.cancelScreenshotPicker() }
}

/// The floating control at the top of the page while picking.
struct ScreenshotControl: View {
    let model: BrowserModel

    var body: some View {
        let mode = Binding<ScreenshotMode>(
            get: { model.screenshotPicker ?? .area },
            set: { model.setScreenshotPickerMode($0) }
        )
        HStack(spacing: 10) {
            Picker("Capture", selection: mode) {
                Text("Area").tag(ScreenshotMode.area)
                Text("Element").tag(ScreenshotMode.element)
                Text("Full Page").tag(ScreenshotMode.page)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Text(model.screenshotPicker == .element ? LocalizedStringKey("Click an element") : LocalizedStringKey("Drag over an area"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Button {
                model.cancelScreenshotPicker()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Cancel (Esc)")
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .floatingGlass(in: Capsule())
        .onExitCommand { model.cancelScreenshotPicker() }
    }
}

/// A short confirmation at the bottom of the page, like "Screenshot copied".
struct NoticeView: View {
    let model: BrowserModel

    var body: some View {
        if let notice = model.notice {
            Label(notice, systemImage: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14)
                .frame(height: 34)
                .floatingGlass(in: Capsule())
                .transition(.opacity)
        }
    }
}
