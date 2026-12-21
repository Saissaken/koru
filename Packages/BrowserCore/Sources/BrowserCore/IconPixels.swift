import Foundation

/// A site icon after decoding: premultiplied RGBA, 8 bits a channel, sRGB, rows top to bottom.
///
/// Site icons come from any web server. Image decoders are a classic way into a process, so
/// Koru never decodes them in the app: a sandboxed XPC service with no network and no files
/// (`IconDecoder`) turns the bytes into these pixels, and the app only checks their size and
/// copies them. The disk cache keeps the same pixels, so a cached icon is never decoded either.
public struct IconPixels: Equatable, Sendable {
    /// The largest side kept, in pixels: the biggest icon (20 points) at 3×.
    public static let maxSide = 64
    /// The largest file sent to the decoder.
    public static let maxSourceBytes = 1_000_000
    /// Starts every cached icon, so a file from an older Koru (the site's own bytes) is refused.
    static let cacheMagic = Data("KORUICN1".utf8)

    public let width: Int
    public let height: Int
    public let rgba: Data

    /// Nil unless both sides are 1…`maxSide` and there are exactly 4 bytes a pixel.
    public init?(width: Int, height: Int, rgba: Data) {
        guard (1...Self.maxSide).contains(width), (1...Self.maxSide).contains(height),
              rgba.count == width * height * 4 else { return nil }
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    /// The size an image of `width` × `height` is drawn at: the same, or smaller to fit
    /// `maxSide` with its proportions kept. Nil for an empty or absurd size.
    public static func fittedSize(width: Double, height: Double, maxSide: Int = IconPixels.maxSide) -> (width: Int, height: Int)? {
        guard width.isFinite, height.isFinite, width >= 1, height >= 1, maxSide >= 1 else { return nil }
        let side = Double(min(maxSide, Self.maxSide))
        let scale = min(1, side / max(width, height))
        let fitted = (width: Int((width * scale).rounded()), height: Int((height * scale).rounded()))
        return (max(1, min(Int(side), fitted.width)), max(1, min(Int(side), fitted.height)))
    }

    /// The file the disk cache keeps: the magic, width and height (one byte each) and the pixels.
    public var cacheData: Data {
        var data = Self.cacheMagic
        data.append(UInt8(width))
        data.append(UInt8(height))
        data.append(rgba)
        return data
    }

    /// Reads a cache file; nil for anything else, a truncated file included.
    public init?(cacheData data: Data) {
        let header = Self.cacheMagic.count + 2
        guard data.count > header, data.prefix(Self.cacheMagic.count) == Self.cacheMagic else { return nil }
        let start = data.startIndex + Self.cacheMagic.count
        self.init(width: Int(data[start]), height: Int(data[start + 1]), rgba: Data(data.dropFirst(header)))
    }
}
