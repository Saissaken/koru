import Foundation

/// Which site icons Koru decodes. Icons are decoded in the app's own process, outside WebKit's
/// sandbox, so only the formats icons really use get that far: PNG, ICO, GIF, JPEG, WebP and
/// SVG. Anything else a server sends as its "favicon" (TIFF, PDF, PSD, JPEG 2000, HEIC, OpenEXR,
/// camera raw: the image parsers attacks have gone after) is dropped before an image decoder sees it.
public enum FaviconFormat {
    /// Icons larger than this aren't icons.
    public static let maxBytes = 512 * 1024

    public static func isAllowed(_ data: Data) -> Bool {
        guard data.count >= 4, data.count <= maxBytes else { return false }
        let bytes = [UInt8](data.prefix(16))
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return true } // PNG
        if bytes.starts(with: [0x00, 0x00, 0x01, 0x00]) { return true } // ICO
        if bytes.starts(with: Array("GIF87a".utf8)) || bytes.starts(with: Array("GIF89a".utf8)) { return true }
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return true } // JPEG
        if bytes.count >= 12, bytes.starts(with: Array("RIFF".utf8)), Array(bytes[8..<12]) == Array("WEBP".utf8) { return true }
        return isSVG(data)
    }

    /// Text that starts, after a byte order mark and white space, with an XML declaration, a
    /// comment, a doctype or `<svg`, and names svg near the start.
    private static func isSVG(_ data: Data) -> Bool {
        let head = String(decoding: data.prefix(1024), as: UTF8.self)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}")))
            .lowercased()
        guard head.hasPrefix("<?xml") || head.hasPrefix("<svg") || head.hasPrefix("<!--") || head.hasPrefix("<!doctype svg") else { return false }
        return head.contains("<svg")
    }
}
