import AppKit
import BrowserCore

extension PageColor {
    /// An AppKit color as sRGB components; nil for patterns and other colors without them.
    init?(_ color: NSColor) {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        self.init(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent, alpha: rgb.alphaComponent)
    }
}
