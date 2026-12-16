import AppKit
import QuartzCore

/// Confetti over the whole window, the first time Koru opens after an update. Two bursts from
/// the bottom corners arc up and fall back, spinning, and fade out within a few seconds.
/// It never takes a click, and with Reduce Motion on it doesn't play at all.
@MainActor
final class ConfettiView: NSView {
    /// When the system asks for less motion, nothing plays.
    static var isAllowed: Bool { playsWithReduceMotion || !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// The smoke test turns this on to picture the confetti on a Mac that has Reduce Motion on.
    static var playsWithReduceMotion = false

    private var waiting = false
    /// Bursts played since launch, for the smoke test.
    private(set) static var bursts = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Clicks go to whatever is under the confetti.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Throws one burst, or waits until the window is on screen if it isn't yet.
    func burst() {
        guard Self.isAllowed else { return }
        guard window != nil, bounds.width > 100, bounds.height > 100 else {
            waiting = true
            return
        }
        play()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard waiting, window != nil else { return }
        waiting = false
        // Give the window a moment to appear, so the burst is seen from its first frame.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            self?.burst()
        }
    }

    private func play() {
        guard let host = layer else { return }
        let size = bounds.size
        let scale = window?.backingScaleFactor ?? 2
        let speed = max(620, size.height * 1.2)
        // In the host layer's own time, or the emitters could start in its future and never pop.
        let start = host.convertTime(CACurrentMediaTime(), from: nil)
        Self.bursts += 1

        // Bottom corners, aimed up and in. Layer coordinates have y up.
        let cannons: [(x: CGFloat, angle: CGFloat)] = [(0, .pi / 2 - 0.42), (size.width, .pi / 2 + 0.42)]
        let emitters = cannons.map { cannon -> CAEmitterLayer in
            let emitter = CAEmitterLayer()
            emitter.frame = CGRect(origin: .zero, size: size)
            emitter.emitterPosition = CGPoint(x: cannon.x, y: -12)
            emitter.emitterShape = .point
            emitter.renderMode = .unordered
            emitter.beginTime = start
            emitter.emitterCells = Self.cells(speed: speed, angle: cannon.angle, contentsScale: scale)
            host.addSublayer(emitter)
            return emitter
        }

        Task { @MainActor in
            // A short pop, then the pieces already in the air finish their flight.
            try? await Task.sleep(for: .milliseconds(160))
            for emitter in emitters { emitter.birthRate = 0 }
            try? await Task.sleep(for: .seconds(6))
            for emitter in emitters { emitter.removeFromSuperlayer() }
        }
    }

    /// Koru's greens with a few bright party colors, so it reads as a celebration and as Koru.
    private static let colors: [NSColor] = [
        NSColor(srgbRed: 0.204, green: 0.765, blue: 0.561, alpha: 1), // Savia
        NSColor(srgbRed: 0.608, green: 0.941, blue: 0.761, alpha: 1), // Brote
        NSColor(srgbRed: 0.059, green: 0.369, blue: 0.271, alpha: 1), // Fronda
        .systemYellow, .systemPink, .systemBlue, .systemOrange, .systemPurple,
    ]

    private static func cells(speed: CGFloat, angle: CGFloat, contentsScale: CGFloat) -> [CAEmitterCell] {
        let shapes = [Shape.strip, .square, .dot]
        var cells: [CAEmitterCell] = []
        for (index, color) in colors.enumerated() {
            let cell = CAEmitterCell()
            cell.contents = shapes[index % shapes.count].image(scale: contentsScale)
            cell.contentsScale = contentsScale
            cell.color = color.cgColor
            cell.birthRate = 26
            cell.lifetime = 5.5
            cell.lifetimeRange = 1.2
            cell.velocity = speed
            cell.velocityRange = speed * 0.28
            cell.emissionLongitude = angle
            cell.emissionRange = 0.38
            cell.yAcceleration = -speed * 0.78
            cell.xAcceleration = 0
            cell.spin = 3.2
            cell.spinRange = 7
            cell.scale = 1
            cell.scaleRange = 0.45
            // A gentle shimmer as each piece turns, then the fade at the end of its fall.
            cell.redRange = 0.06
            cell.greenRange = 0.06
            cell.blueRange = 0.06
            cell.alphaRange = 0.15
            cell.alphaSpeed = -0.16
            cells.append(cell)
        }
        return cells
    }

    private enum Shape {
        case strip, square, dot

        /// White shapes; each cell tints its own.
        func image(scale: CGFloat) -> CGImage? {
            let size: CGSize = switch self {
            case .strip: CGSize(width: 11, height: 4.5)
            case .square: CGSize(width: 7, height: 7)
            case .dot: CGSize(width: 6.5, height: 6.5)
            }
            let width = Int((size.width * scale).rounded(.up)), height = Int((size.height * scale).rounded(.up))
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.scaleBy(x: scale, y: scale)
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            let rect = CGRect(origin: .zero, size: size)
            switch self {
            case .strip: context.addPath(CGPath(roundedRect: rect, cornerWidth: 1.6, cornerHeight: 1.6, transform: nil))
            case .square: context.addPath(CGPath(roundedRect: rect, cornerWidth: 1.4, cornerHeight: 1.4, transform: nil))
            case .dot: context.addEllipse(in: rect)
            }
            context.fillPath()
            return context.makeImage()
        }
    }
}
