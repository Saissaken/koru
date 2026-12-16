import AppKit

/// Download progress as a bar on the app's Dock icon, like Safari and Chrome. Gone when nothing
/// is downloading. Redraws only when the bar moves by a visible step, as progress reports many
/// times a second.
@MainActor
final class DockProgress {
    static let shared = DockProgress()

    /// 50 steps: 2% each, about one pixel of the bar.
    private static let steps = 50.0
    private var bar: NSProgressIndicator?
    private var step: Int?

    func show(_ fraction: Double?) {
        let newStep = fraction.map { Int(($0 * Self.steps).rounded(.down)) }
        guard newStep != step else { return }
        step = newStep
        let tile = NSApp.dockTile
        guard let fraction else {
            bar = nil
            tile.contentView = nil
            tile.display()
            return
        }
        let bar = bar ?? install(in: tile)
        bar.doubleValue = fraction
        tile.display()
    }

    private func install(in tile: NSDockTile) -> NSProgressIndicator {
        let size = tile.size
        let icon = NSImageView(frame: NSRect(origin: .zero, size: size))
        icon.image = NSApp.applicationIconImage
        let bar = NSProgressIndicator(frame: NSRect(x: size.width * 0.12, y: size.height * 0.08,
                                                    width: size.width * 0.76, height: size.height * 0.12))
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 1
        icon.addSubview(bar)
        tile.contentView = icon
        self.bar = bar
        return bar
    }
}
