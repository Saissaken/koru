import Foundation

// Safari keeps its data in its own formats: a binary cookie file, a property list of
// bookmarks and an SQLite history. The Mac side reads the files; the parsing lives here,
// so it runs in tests on Linux.

/// Reads Safari's cookies, bookmarks and history rows.
public enum SafariData {
    /// Why a Safari file couldn't be read.
    public enum ParseError: Error, Equatable, Sendable {
        /// The file doesn't start with Safari's cookie file header.
        case notBinaryCookies
        /// The file ends before its own table of pages does.
        case truncated
        /// The file isn't a property list with a bookmark tree in it.
        case notBookmarks
    }

    // MARK: Cookies

    /// Reads `Cookies.binarycookies`. A page or cookie that doesn't fit inside the file is
    /// skipped; a file that isn't a cookie file at all throws.
    public static func cookies(binaryCookies data: Data) throws -> [ImportedCookie] {
        let file = ByteReader(bytes: ArraySlice([UInt8](data)))
        guard file.count >= 8, Array(file.bytes.prefix(4)) == Array("cook".utf8) else {
            throw ParseError.notBinaryCookies
        }
        guard let pageCount = file.uint32(at: 4, bigEndian: true),
              pageCount <= (file.count - 8) / 4 else { throw ParseError.truncated }
        var cookies: [ImportedCookie] = []
        var pageStart = 8 + pageCount * 4
        for index in 0..<pageCount {
            guard let size = file.uint32(at: 8 + index * 4, bigEndian: true),
                  let page = file.slice(from: pageStart, count: size) else { break }
            cookies += pageCookies(page)
            pageStart += size
        }
        return cookies
    }

    /// The cookies on one page: a header, the count, then where each cookie starts.
    private static func pageCookies(_ page: ByteReader) -> [ImportedCookie] {
        guard page.uint32(at: 0, bigEndian: true) == 0x100,
              let count = page.uint32(at: 4, bigEndian: false),
              count <= (page.count - 8) / 4 else { return [] }
        return (0..<count).compactMap { index in
            guard let offset = page.uint32(at: 8 + index * 4, bigEndian: false) else { return nil }
            return cookie(in: page, at: offset)
        }
    }

    /// One cookie record; nil when it's cut off or its strings point outside it.
    private static func cookie(in page: ByteReader, at offset: Int) -> ImportedCookie? {
        let headerSize = 56
        guard let size = page.uint32(at: offset, bigEndian: false), size >= headerSize,
              let record = page.slice(from: offset, count: size),
              let flags = record.uint32(at: 8, bigEndian: false),
              let domain = record.string(pointedToAt: 16),
              let name = record.string(pointedToAt: 20),
              let path = record.string(pointedToAt: 24),
              let value = record.string(pointedToAt: 28),
              let expiry = record.float64(at: 40) else { return nil }
        let expires = expiry.isFinite && expiry > 0 ? Date(timeIntervalSinceReferenceDate: expiry) : nil
        return ImportedCookie(domain: domain, name: name, value: value, path: path, expires: expires,
                              isSecure: flags & 1 != 0, isHTTPOnly: flags & 4 != 0, sameSite: nil)
    }

    // MARK: Bookmarks

    /// Safari's names for its top folders, and what Koru calls them.
    static let topFolderNames = [
        "BookmarksBar": "Favorites",
        "BookmarksMenu": "Bookmarks Menu",
        "com.apple.ReadingList": "Reading List",
    ]

    /// Folders nested deeper than this are left out, so a hostile file can't exhaust the stack.
    static let maxFolderDepth = 64

    /// Reads `Bookmarks.plist`: every web page in it, in the file's order, with its folders.
    /// Reading List items land in a "Reading List" folder; History (a proxy) is skipped.
    public static func bookmarks(plist data: Data) throws -> [ImportedPage] {
        let root: Any
        do {
            root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            throw ParseError.notBookmarks
        }
        guard let tree = root as? [String: Any] else { throw ParseError.notBookmarks }
        var pages: [ImportedPage] = []
        collect(children(of: tree), folder: [], into: &pages)
        return pages
    }

    private static func collect(_ nodes: [[String: Any]], folder: [String], into pages: inout [ImportedPage]) {
        guard folder.count < maxFolderDepth else { return }
        for node in nodes {
            switch node["WebBookmarkType"] as? String {
            case "WebBookmarkTypeList":
                let title = node["Title"] as? String ?? ""
                let name = folder.isEmpty ? topFolderNames[title] ?? title : title
                collect(children(of: node), folder: folder + [name], into: &pages)
            case "WebBookmarkTypeLeaf":
                if let page = bookmark(node, folder: folder) { pages.append(page) }
            default:
                continue
            }
        }
    }

    private static func children(of node: [String: Any]) -> [[String: Any]] {
        guard let children = node["Children"] as? [Any] else { return [] }
        return children.compactMap { $0 as? [String: Any] }
    }

    private static func bookmark(_ node: [String: Any], folder: [String]) -> ImportedPage? {
        guard let address = node["URLString"] as? String, let url = BrowserImport.webURL(address) else { return nil }
        let title = (node["URIDictionary"] as? [String: Any])?["title"] as? String ?? ""
        let added = (node["ReadingList"] as? [String: Any])?["DateAdded"] as? Date
        return ImportedPage(url: url, title: title.isEmpty ? address : title, folder: folder, addedAt: added)
    }

    // MARK: History

    /// One row of Safari's `History.db`. `lastVisit` is `history_visits.visit_time`: seconds
    /// since 2001-01-01. Nil for anything that isn't a web page.
    public static func historyEntry(url: String, title: String?, visitCount: Int, lastVisit: Double) -> HistoryEntry? {
        guard let parsed = BrowserImport.webURL(url) else { return nil }
        let date = lastVisit.isFinite ? Date(timeIntervalSinceReferenceDate: lastVisit) : .distantPast
        return HistoryEntry(url: parsed, title: title ?? "", lastVisitedAt: date, visitCount: max(1, visitCount))
    }
}

/// Reads numbers and strings out of bytes without ever reading past the end.
/// Offsets count from the start of `bytes`, whatever its indices.
private struct ByteReader {
    let bytes: ArraySlice<UInt8>

    var count: Int { bytes.count }

    /// A reader over `length` bytes from `offset`; nil when they're not all there.
    func slice(from offset: Int, count length: Int) -> ByteReader? {
        guard offset >= 0, length >= 0, offset <= count - length else { return nil }
        let start = bytes.startIndex + offset
        return ByteReader(bytes: bytes[start..<(start + length)])
    }

    /// An unsigned number of `size` bytes, built one byte at a time.
    func unsigned(at offset: Int, size: Int, bigEndian: Bool) -> UInt64? {
        guard size > 0, size <= 8, offset >= 0, offset <= count - size else { return nil }
        let start = bytes.startIndex + offset
        var value: UInt64 = 0
        for index in 0..<size {
            let position = bigEndian ? start + index : start + size - 1 - index
            value = (value << 8) | UInt64(bytes[position])
        }
        return value
    }

    func uint32(at offset: Int, bigEndian: Bool) -> Int? {
        unsigned(at: offset, size: 4, bigEndian: bigEndian).flatMap { Int(exactly: $0) }
    }

    /// A little-endian double.
    func float64(at offset: Int) -> Double? {
        unsigned(at: offset, size: 8, bigEndian: false).map { Double(bitPattern: $0) }
    }

    /// The NUL-terminated UTF-8 string that starts where the number at `pointer` says.
    func string(pointedToAt pointer: Int) -> String? {
        guard let offset = uint32(at: pointer, bigEndian: false), offset < count else { return nil }
        let start = bytes.startIndex + offset
        guard let end = bytes[start...].firstIndex(of: 0) else { return nil }
        return String(decoding: bytes[start..<end], as: UTF8.self)
    }
}
