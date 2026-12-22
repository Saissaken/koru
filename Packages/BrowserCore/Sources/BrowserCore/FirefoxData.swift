import Foundation

/// Firefox's and Zen's files, read the same way: `profiles.ini` lists the profiles, each
/// profile's `places.sqlite` holds history and bookmarks, `cookies.sqlite` the sign-ins, in plain
/// text (Firefox doesn't encrypt cookies). The Mac side runs the SQL; the rows land here.
public enum FirefoxData {
    /// The profiles in `profiles.ini`: each folder relative to the data folder, and its name.
    /// The default one first. Profiles kept outside the data folder (`IsRelative=0`) are left out.
    /// Firefox's own names for the profiles it makes ("default-release", Zen's "Default (release)",
    /// "dev-edition-default") become `browserName`. When an `[Install…]` section names the profile
    /// in use, the old "default" profile that Firefox 67 left unused is skipped.
    public static func profiles(ini text: String, browserName: String) -> [(folder: String, name: String)] {
        var sections: [[String: String]] = []
        var current: [String: String]?
        var defaults = Set<String>()
        var inInstall = false
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                if let current { sections.append(current) }
                inInstall = line.hasPrefix("[Install")
                current = line.hasPrefix("[Profile") ? [:] : nil
                continue
            }
            guard let equals = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<equals]), value = String(line[line.index(after: equals)...])
            if inInstall, key == "Default" { defaults.insert(value) }
            current?[key] = value
        }
        if let current { sections.append(current) }
        let profiles: [(folder: String, name: String, isDefault: Bool)] = sections.compactMap { section in
            guard let path = section["Path"], isRelativeProfilePath(path), section["IsRelative"] != "0" else { return nil }
            let given = (section["Name"] ?? "").trimmingCharacters(in: .whitespaces)
            let lower = given.lowercased()
            if lower == "default", !defaults.isEmpty, !defaults.contains(path) { return nil }
            let isFirefoxs = lower.isEmpty || lower.hasPrefix("default") || lower.hasSuffix("-default")
            return (path, isFirefoxs ? browserName : given, defaults.contains(path) || section["Default"] == "1")
        }
        // A stable sort: the default first, the rest as listed.
        return profiles.enumerated()
            .sorted { ($0.element.isDefault ? 0 : 1, $0.offset) < ($1.element.isDefault ? 0 : 1, $1.offset) }
            .map { ($0.element.folder, $0.element.name) }
    }

    /// A profile folder inside the data folder, like "Profiles/abc.default-release": every part a
    /// plain folder name, so a `profiles.ini` another app wrote can't point the import elsewhere
    /// ("../../Library/Keychains", "/etc").
    static func isRelativeProfilePath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return !parts.isEmpty && parts.count <= 8 && parts.allSatisfy { ChromiumData.isProfileFolder(String($0)) }
    }

    /// Firefox stores times as microseconds since 1970.
    public static func date(microseconds: Int64) -> Date? {
        microseconds > 0 ? Date(timeIntervalSince1970: Double(microseconds) / 1_000_000) : nil
    }

    /// A row of `moz_places`.
    public static func historyEntry(url: String, title: String?, visitCount: Int, lastVisitDate: Int64) -> HistoryEntry? {
        guard let page = BrowserImport.webURL(url) else { return nil }
        return HistoryEntry(url: page, title: title ?? "", lastVisitedAt: date(microseconds: lastVisitDate) ?? .distantPast,
                            visitCount: max(visitCount, 1))
    }

    /// A row of `moz_bookmarks` joined with its page: folders have no `url`.
    public struct BookmarkRow: Sendable {
        public var id: Int64
        public var parent: Int64
        public var title: String
        public var url: String?
        public var position: Int64
        public var dateAdded: Int64

        public init(id: Int64, parent: Int64, title: String, url: String?, position: Int64 = 0, dateAdded: Int64 = 0) {
            self.id = id
            self.parent = parent
            self.title = title
            self.url = url
            self.position = position
            self.dateAdded = dateAdded
        }
    }

    /// Firefox's hidden root folder and the names its top folders show (they're stored untranslated).
    static let rootID: Int64 = 1
    static let rootNames = ["toolbar": "Bookmarks Toolbar", "menu": "Bookmarks Menu", "unfiled": "Other Bookmarks",
                            "mobile": "Mobile Bookmarks"]

    /// The bookmarks with their folders, outermost first. Firefox's own roots ("Bookmarks Toolbar",
    /// "Bookmarks Menu"...) name the top folder, like Chrome's "Bookmarks Bar"; the hidden root
    /// (id 1) and tags (under "tags") are left out. They come in Firefox's order: the tree read
    /// top to bottom, each folder's bookmarks by their position.
    public static func bookmarks(_ rows: [BookmarkRow]) -> [ImportedPage] {
        let folders = Dictionary(rows.filter { $0.url == nil }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        /// The folder names and the positions from the top down to `row`, or nil under "tags".
        func place(_ row: BookmarkRow) -> (names: [String], order: [Int64])? {
            var names: [String] = []
            var order = [row.position]
            var id = row.parent
            var seen = Set<Int64>()
            while let folder = folders[id], folder.parent != 0, seen.insert(id).inserted {
                // A hostile file can chain folders without end: deeper than any real tree, it's left out.
                guard names.count < SafariData.maxFolderDepth else { return nil }
                if folder.parent == rootID, folder.title == "tags" { return nil }
                names.insert(folder.parent == rootID ? rootNames[folder.title] ?? folder.title : folder.title, at: 0)
                order.insert(folder.position, at: 0)
                id = folder.parent
            }
            return (names, order)
        }
        let placed: [(page: ImportedPage, order: [Int64])] = rows.compactMap { row in
            guard let address = row.url, let url = BrowserImport.webURL(address), let place = place(row) else { return nil }
            let page = ImportedPage(url: url, title: row.title, folder: place.names.filter { !$0.isEmpty },
                                    addedAt: date(microseconds: row.dateAdded))
            return (page, place.order)
        }
        return placed.sorted { $0.order.lexicographicallyPrecedes($1.order) }.map(\.page)
    }

    /// A row of `moz_cookies`. `expiry` is in seconds in older profiles and milliseconds in newer
    /// ones; `sameSite` is Firefox's number: 0 none, 1 lax, 2 strict. No expiry: a session cookie.
    public static func cookie(host: String, name: String, value: String, path: String = "/", expiry: Int64 = 0,
                              isSecure: Bool = false, isHTTPOnly: Bool = false, sameSite: Int = 0) -> ImportedCookie {
        let same: ImportedCookie.SameSite? = switch sameSite {
        case 0: ImportedCookie.SameSite.none
        case 1: .lax
        case 2: .strict
        default: nil
        }
        // Seconds since 1970 stay below 10^11 until the year 5138.
        let seconds = expiry > 100_000_000_000 ? Double(expiry) / 1000 : Double(expiry)
        let expires = expiry <= 0 ? nil : Date(timeIntervalSince1970: seconds)
        return ImportedCookie(domain: host, name: name, value: value, path: path, expires: expires,
                              isSecure: isSecure, isHTTPOnly: isHTTPOnly, sameSite: same)
    }
}
