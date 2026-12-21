import Foundation

/// Files that Chromium browsers (Chrome, Arc) share: bookmarks, profile names, history rows and
/// cookie rows. Reading SQLite and decrypting cookies happen on the Mac side; the rules are here.
public enum ChromiumData {
    public enum ParseError: Error, Equatable, Sendable { case notJSON }

    /// Seconds between 1601-01-01, where Chromium counts from, and 1970-01-01.
    static let epochOffset: Double = 11_644_473_600

    /// A Chromium time (microseconds since 1601) as a date. Nil for 0, Chromium's "never".
    public static func date(_ microseconds: Int64) -> Date? {
        guard microseconds > 0 else { return nil }
        return Date(timeIntervalSince1970: Double(microseconds) / 1_000_000 - epochOffset)
    }

    static func date(_ microseconds: String?) -> Date? {
        microseconds.flatMap { Int64($0) }.flatMap(date)
    }

    // MARK: Profiles

    /// Whether a name from the other browser's files can be a profile folder: one plain folder
    /// name inside its data folder. "../../Library/Keychains" or "/etc" never are, so a damaged or
    /// planted `Local State` or sidebar file can't make Koru read files outside that folder.
    public static func isProfileFolder(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= 255, name != ".", name != ".." else { return false }
        return !name.contains("/") && !name.contains("\\") && !name.contains(":")
            && !name.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    /// The profiles listed in `Local State`, as (folder, name), in Chromium's order. Names that
    /// aren't a plain folder name are left out.
    public static func profiles(localState data: Data) throws -> [(folder: String, name: String)] {
        let root = try object(data)
        let profile = root["profile"] as? [String: Any] ?? [:]
        let cache = (profile["info_cache"] as? [String: Any] ?? [:]).filter { isProfileFolder($0.key) }
        var folders = (profile["profiles_order"] as? [String] ?? []).filter { cache[$0] != nil }
        for folder in cache.keys.sorted() where !folders.contains(folder) { folders.append(folder) }
        return folders.map { folder in
            let info = cache[folder] as? [String: Any]
            let name = (info?["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? folder
            return (folder, name)
        }
    }

    // MARK: Bookmarks

    /// Every bookmark in a profile's `Bookmarks` file, with its folders, in order.
    public static func bookmarks(_ data: Data) throws -> [ImportedPage] {
        let root = try object(data)
        let roots = root["roots"] as? [String: Any] ?? [:]
        var pages: [ImportedPage] = []
        for key in ["bookmark_bar", "other", "synced"] {
            guard let node = roots[key] as? [String: Any] else { continue }
            let name = (node["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? rootNames[key] ?? key
            collect(node["children"] as? [Any] ?? [], folder: [name], depth: 0, into: &pages)
        }
        return pages
    }

    static let rootNames = ["bookmark_bar": "Bookmarks Bar", "other": "Other Bookmarks", "synced": "Mobile Bookmarks"]
    /// Deeper folders are left out, so a broken file can't run the stack out.
    static let maxDepth = 64

    private static func collect(_ nodes: [Any], folder: [String], depth: Int, into pages: inout [ImportedPage]) {
        guard depth < maxDepth else { return }
        for case let node as [String: Any] in nodes {
            let name = node["name"] as? String ?? ""
            switch node["type"] as? String {
            case "url":
                guard let url = BrowserImport.webURL(node["url"] as? String) else { continue }
                pages.append(ImportedPage(url: url, title: name.isEmpty ? url.absoluteString : name, folder: folder,
                                          addedAt: date(node["date_added"] as? String)))
            case "folder":
                collect(node["children"] as? [Any] ?? [], folder: folder + [name], depth: depth + 1, into: &pages)
            default:
                continue
            }
        }
    }

    // MARK: History

    /// A row of the `urls` table of a profile's `History` database.
    public static func historyEntry(url: String, title: String?, visitCount: Int, lastVisitTime: Int64) -> HistoryEntry? {
        guard let page = BrowserImport.webURL(url) else { return nil }
        return HistoryEntry(url: page, title: title ?? "", lastVisitedAt: date(lastVisitTime) ?? .distantPast,
                            visitCount: max(visitCount, 1))
    }

    // MARK: Cookies

    /// The ciphertext of an encrypted cookie value: what follows the "v10" or "v11" prefix that
    /// macOS Chromium writes. Nil for any other format.
    public static func ciphertext(_ encrypted: Data) -> Data? {
        let bytes = [UInt8](encrypted)
        guard bytes.count > 3, bytes[0] == UInt8(ascii: "v"), bytes[1] == UInt8(ascii: "1"),
              bytes[2] == UInt8(ascii: "0") || bytes[2] == UInt8(ascii: "1") else { return nil }
        return Data(bytes[3...])
    }

    /// The salt, rounds and key size Chromium on macOS derives its cookie key with (PBKDF2-SHA1)
    /// from the Keychain password; the cipher is AES-128-CBC with an IV of 16 spaces.
    public static let keySalt = Data("saltysalt".utf8)
    public static let keyRounds = 1003
    public static let keyLength = 16
    public static let initializationVector = Data(repeating: 0x20, count: 16)

    /// Databases from version 24 on put a SHA-256 of the cookie's domain before the value.
    public static let domainHashVersion = 24

    /// The value of a cookie from its row: the plain `value` column, or the decrypted
    /// `encrypted_value` with the domain hash removed. Nil when neither gives text.
    public static func cookieValue(plain: String, decrypted: Data?, databaseVersion: Int) -> String? {
        if !plain.isEmpty { return plain }
        guard var bytes = decrypted.map({ [UInt8]($0) }) else { return nil }
        if databaseVersion >= domainHashVersion {
            guard bytes.count >= 32 else { return nil }
            bytes.removeFirst(32)
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    /// A row of the `cookies` table as a cookie. `sameSite` is Chromium's number: -1 unset, 0 none, 1 lax, 2 strict.
    public static func cookie(host: String, name: String, value: String, path: String = "/", expiresUTC: Int64 = 0,
                              isPersistent: Bool = false, isSecure: Bool = false, isHTTPOnly: Bool = false,
                              sameSite: Int = -1) -> ImportedCookie {
        let same: ImportedCookie.SameSite? = switch sameSite {
        case 0: ImportedCookie.SameSite.none
        case 1: .lax
        case 2: .strict
        default: nil
        }
        return ImportedCookie(domain: host, name: name, value: value, path: path,
                              expires: isPersistent ? date(expiresUTC) : nil,
                              isSecure: isSecure, isHTTPOnly: isHTTPOnly, sameSite: same)
    }

    // MARK: Helpers

    static func object(_ data: Data) throws -> [String: Any] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ParseError.notJSON }
        return root
    }
}
