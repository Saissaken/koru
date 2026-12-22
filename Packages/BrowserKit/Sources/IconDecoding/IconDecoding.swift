import BrowserCore
import CoreGraphics
import Foundation

/// What the `IconDecoder` XPC service offers: site icon bytes in, `IconPixels` out; and a full-page
/// screenshot's PDF in, a PNG out. Shared by the app (the caller) and the service. The service has
/// no network and no file access, so a decoder bug a hostile icon or page triggers stays in a
/// process that holds nothing.
@objc(KoruIconDecoding)
public protocol IconDecoding {
    /// Decodes `data` and returns premultiplied sRGB RGBA pixels, at most `maxSide` a side, with
    /// their width and height; nil pixels when the bytes aren't an image.
    func decode(_ data: Data, maxSide: Int, reply: @escaping @Sendable (Data?, Int, Int) -> Void)

    /// Draws every page of `data`, a PDF WebKit made of a whole page, top to bottom on white, at
    /// `preferredScale` (less for very long pages: `ScreenshotGeometry.renderScale`), and returns
    /// it as a PNG with its width and height in pixels; nil when the bytes aren't such a PDF.
    func renderPDF(_ data: Data, preferredScale: Double, reply: @escaping @Sendable (Data?, Int, Int) -> Void)
}

public enum IconDecoderService {
    /// The service's bundle identifier, at Koru.app/Contents/XPCServices.
    public static let name = "com.saissaken.koru.IconDecoder"
}

extension IconPixels {
    /// The pixels as an image, copied as they are: nothing here parses a file format.
    public var cgImage: CGImage? {
        guard let provider = CGDataProvider(data: rgba as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}
