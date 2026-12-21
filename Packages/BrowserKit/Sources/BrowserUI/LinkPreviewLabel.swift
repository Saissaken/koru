import AppKit
import BrowserCore

/// The address of the link under the pointer, in a small pill at the bottom of the page, like
/// Safari's status bar but only while you point at a link. Timing lives in `LinkPreview`.
/// It moves to the other corner when the pointer is over it, and never takes clicks.
@MainActor
final class LinkPreviewLabel: NSView {
    static let margin: CGFloat = 6

    private let label = NSTextField(labelWithString: "")
    private var preview = LinkPreview()
    private var tick: Task<Void, Never>?
    private var leading: NSLayoutConstraint?
    private var trailing: NSLayoutConstraint?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = CornerRadius.small
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.5
        alphaValue = 0
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingMiddle
        label.maximumNumberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Pins the pill to the bottom of `container`, at most 60% of its width.
    func place(in container: NSView) {
        translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(self)
        let leading = leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.margin)
        self.leading = leading
        trailing = trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Self.margin)
        NSLayoutConstraint.activate([
            leading,
            bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Self.margin),
            widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor, multiplier: 0.6),
        ])
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.95).cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The page says the pointer is on a link, or on none.
    func hover(_ url: URL?) {
        preview.hover(url, at: Date())
        apply()
    }

    /// Hides it at once: the page behind it changed.
    func reset() {
        preview.reset()
        apply()
    }

    private func apply() {
        tick?.cancel()
        tick = nil
        if let deadline = preview.deadline {
            tick = Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(deadline.timeIntervalSinceNow, 0)))
                guard !Task.isCancelled, let self else { return }
                preview.tick(at: max(Date(), deadline))
                apply()
            }
        }
        let visible = preview.text != nil
        if let text = preview.text {
            label.stringValue = text
            avoidPointer()
        }
        guard (alphaValue > 0) != visible else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = visible ? 0.12 : 0.18
            animator().alphaValue = visible ? 1 : 0
        }
    }

    /// Over the link it describes, the pill would hide it: it goes to the other corner then.
    private func avoidPointer() {
        guard let container = superview, let window, let leading, let trailing else { return }
        let pointer = container.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        let corner = NSRect(x: 0, y: 0, width: container.bounds.width * 0.6 + Self.margin, height: 40)
        let flipped = container.isFlipped
            ? NSRect(x: corner.minX, y: container.bounds.height - corner.height, width: corner.width, height: corner.height)
            : corner
        let onTrailing = flipped.contains(pointer)
        guard leading.isActive == onTrailing else { return }
        leading.isActive = !onTrailing
        trailing.isActive = onTrailing
    }
}
