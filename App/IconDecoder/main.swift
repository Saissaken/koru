// IconDecoder: the XPC service that decodes site icons, and draws full-page screenshots' PDFs,
// for Koru, at Koru.app/Contents/XPCServices/IconDecoder.xpc. It runs in its own sandbox with no
// network and no file access: it gets bytes, returns pixels (`IconPixels`) or a PNG, and holds
// nothing worth taking. A hostile icon or page that crashes or takes over a decoder gets only
// this process.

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

    func renderPDF(_ data: Data, preferredScale: Double, reply: @escaping @Sendable (Data?, Int, Int) -> Void) {
        guard let shot = Self.png(fromPDF: data, preferredScale: preferredScale) else {
            reply(nil, 0, 0)
            return
        }
        reply(shot.png, shot.width, shot.height)
    }

    /// Every page of the PDF, top to bottom on white, in one PNG.
    static func png(fromPDF data: Data, preferredScale: Double) -> (png: Data, width: Int, height: Int)? {
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
              document.numberOfPages > 0 else { return nil }
        let pages = (1...document.numberOfPages).compactMap { document.page(at: $0) }
        let boxes = pages.map { $0.getBoxRect(.cropBox) }
        let width = boxes.map(\.width).max() ?? 0
        let height = boxes.reduce(0) { $0 + $1.height }
        guard width >= 1, height >= 1 else { return nil }
        let scale = ScreenshotGeometry.renderScale(width: Double(width), height: Double(height), preferred: preferredScale)
        let pixelsWide = Int((Double(width) * scale).rounded(.up)), pixelsHigh = Int((Double(height) * scale).rounded(.up))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: pixelsWide, height: pixelsHigh, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // The context's origin is at the bottom: the first page goes at the top.
        var top = height
        for (page, box) in zip(pages, boxes) {
            top -= box.height
            let rect = CGRect(x: 0, y: top, width: box.width, height: box.height)
            context.saveGState()
            context.clip(to: rect)
            context.concatenate(page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
            context.drawPDFPage(page)
            context.restoreGState()
        }
        guard let image = context.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return nil }
        return (png, pixelsWide, pixelsHigh)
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
