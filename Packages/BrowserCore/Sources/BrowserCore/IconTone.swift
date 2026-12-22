import Foundation

/// A site icon that is only a dark or only a light shape on nothing, like a black logo without a
/// background: on a sidebar of the same tone it can't be seen, so it's drawn on a small plate.
public enum IconTone: Sendable, Equatable {
    case dark, light
}

extension IconPixels {
    /// Nil for an icon that is seen on any background: colors, both tones, or a background of its own.
    public var tone: IconTone? {
        var (clear, dark, light, visible) = (0, 0, 0, 0)
        var pixel = rgba.startIndex
        while pixel < rgba.endIndex {
            defer { pixel += 4 }
            let alpha = Int(rgba[pixel + 3])
            guard alpha >= 32 else {
                clear += 1
                continue
            }
            visible += 1
            // The colors are premultiplied: back to what the shape is painted with.
            let sum = Int(rgba[pixel]) * 299 + Int(rgba[pixel + 1]) * 587 + Int(rgba[pixel + 2]) * 114
            let luma = sum * 255 / alpha / 1000
            if luma < 80 { dark += 1 } else if luma > 225 { light += 1 }
        }
        // Rounded corners alone don't make a shape: a square keeps its own background.
        guard visible > 0, clear * 100 >= width * height * 12 else { return nil }
        if dark * 100 >= visible * 92 { return .dark }
        if light * 100 >= visible * 92 { return .light }
        return nil
    }
}
