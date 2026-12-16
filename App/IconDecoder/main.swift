// IconDecoder: the XPC service that decodes site icons for Koru, at
// Koru.app/Contents/XPCServices/IconDecoder.xpc. It runs in its own sandbox with no network and
// no file access: it gets bytes, returns pixels (`IconPixels`), and holds nothing worth taking.
// A hostile icon that crashes or takes over an image decoder gets only this process.

import AppKit
import BrowserCore
import IconDecoding

final class IconDecoderListener: NSObject, NSXPCListenerDelegate, IconDecoding {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        newConnection.exportedInterface = NSXPCInterface(with: IconDecoding.self)
        newConnection.exportedObject = self
        newConnection.resume()
        return true
    }

    func decode(_ data: Data, maxSide: Int, reply: @escaping @Sendable (Data?, Int, Int) -> Void) {
        guard let pixels = Self.pixels(from: data, maxSide: maxSide) else {
            reply(nil, 0, 0)
            return
        }
        reply(pixels.rgba, pixels.width, pixels.height)
    }

    /// The image drawn at its largest size, made to fit `maxSide`. Any format NSImage reads
    /// (ICO, PNG, JPEG, GIF, SVG...), so icons look as they did when the app decoded them itself.
    static func pixels(from data: Data, maxSide: Int) -> IconPixels? {
        guard data.count <= IconPixels.maxSourceBytes, let image = NSImage(data: data), image.isValid else { return nil }
        let bitmaps = image.representations
            .map { CGSize(width: $0.pixelsWide, height: $0.pixelsHigh) }
            .filter { $0.width > 0 && $0.height > 0 }
        // A vector image (SVG, PDF) has no pixels of its own: draw it as large as allowed.
        let largest = bitmaps.max { $0.width * $0.height < $1.width * $1.height }
            ?? CGSize(width: image.size.width * Double(IconPixels.maxSide), height: image.size.height * Double(IconPixels.maxSide))
        guard let size = IconPixels.fittedSize(width: largest.width, height: largest.height, maxSide: maxSide),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: size.width * 4,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              context.bytesPerRow == size.width * 4 else { return nil }
        // The representation that best fits the size; a vector image is drawn at it.
        var rect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        guard let bytes = context.data else { return nil }
        return IconPixels(width: size.width, height: size.height, rgba: Data(bytes: bytes, count: size.width * size.height * 4))
    }
}

let iconDecoder = IconDecoderListener()
let listener = NSXPCListener.service()
listener.delegate = iconDecoder
listener.resume()
