import BrowserCore
import Darwin
import Foundation

/// Finds and reads other browsers' files on this Mac. Slow (files, SQLite, the Keychain), so
/// call it off the main thread. It only reads: the other browser's files are never changed.
public enum BrowserDataReader {
    public enum Failure: Error, CustomStringConvertible {
        case notInstalled(ImportSource)
        case needsFullDiskAccess
        case unreadable(String)

        public var description: String {
            switch self {
            case .notInstalled(let source): "\(source.displayName) isn't on this Mac."
            case .needsFullDiskAccess: "Koru needs Full Disk Access to read Safari: System Settings › Privacy & Security › Full Disk Access."
            case .unreadable(let reason): reason
            }
        }
    }

    /// How much history comes over per profile: the most recent pages.
    static let historyLimit = BrowsingHistory.maxEntries

    /// The real home folder. In the sandbox `NSHomeDirectory()` is Koru's container.
    static var home: URL {
        if let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static func url(_ relative: String) -> URL { home.appendingPathComponent(relative) }

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Deletes database copies an unfinished import left in the temporary folder.
    public static func removeLeftovers() { SQLiteSnapshot.removeLeftovers() }

    // MARK: Finding browsers

    /// Every browser Koru knows, whether it's here, and what it holds.
    public static func sources() -> [ImportSourceInfo] {
        ImportSource.allCases.map(info)
    }

    static func info(_ source: ImportSource) -> ImportSourceInfo {
        switch source {
        case .arc:
            // Only files: Arc doesn't have to be installed, running or able to open (it stops on 2026-12-22).
            let profiles = chromiumProfiles(.arc).count
            switch arcSidebar() {
            case .read(let contents):
                return ImportSourceInfo(source: source, found: true, readable: true, spaces: contents.spaces.count,
                                        profiles: max(profiles, Set(contents.spaces.map(\.profileFolder)).count))
            case .missing where profiles == 0:
                return ImportSourceInfo(source: source, found: false, readable: false)
            case .missing, .unreadable:
                return ImportSourceInfo(source: source, found: true, readable: profiles > 0, spaces: 0, profiles: profiles,
                                        note: profiles > 0 ? arcWithoutSpaces : "Arc's sidebar file couldn't be read.")
            }
        case .chrome, .dia, .brave, .edge, .vivaldi:
            guard let userData = userData(source), exists(userData.appendingPathComponent("Local State")) else {
                return ImportSourceInfo(source: source, found: false, readable: false)
            }
            return ImportSourceInfo(source: source, found: true, readable: true, profiles: chromiumProfiles(source).count)
        case .firefox, .zen:
            return firefoxInfo(source)
        case .orion:
            return orionInfo()
        case .safari:
            let folder = url(source.dataFolder)
            guard exists(folder) else { return ImportSourceInfo(source: source, found: false, readable: false) }
            let readable = (try? Data(contentsOf: folder.appendingPathComponent("Bookmarks.plist"), options: .mappedIfSafe)) != nil
            return ImportSourceInfo(source: source, found: true, readable: readable, profiles: 1,
                                    note: readable ? nil : Failure.needsFullDiskAccess.description)
        }
    }

    // MARK: Reading

    /// Everything but sign-ins: spaces and tabs (Arc), favorites, bookmarks and history.
    public static func read(_ source: ImportSource) throws -> ImportedBrowser {
        switch source {
        case .arc: return try readArc()
        case .chrome, .dia, .brave, .edge, .vivaldi: return try readChromium(source)
        case .firefox, .zen: return try readFirefox(source)
        case .orion: return try readOrion()
        case .safari: return try readSafari()
        }
    }

    /// Said when Arc's profiles are on disk but its spaces file isn't readable: the rest still comes over.
    static let arcWithoutSpaces = "Arc's spaces file is missing or unreadable: history, bookmarks and sign-ins come over, spaces and pinned tabs don't."

    enum ArcSidebarFile {
        case read(ArcSidebar.Contents)
        case missing
        case unreadable(String)
    }

    /// Arc's spaces with their pinned tabs, or nil when its file is gone or unreadable.
    public static func arcSpaces() -> [ImportedSpace]? {
        guard case .read(let contents) = arcSidebar() else { return nil }
        return contents.spaces
    }

    static func arcSidebar() -> ArcSidebarFile {
        let sidebar = url(ImportSource.arc.dataFolder).appendingPathComponent("StorableSidebar.json")
        guard exists(sidebar) else { return .missing }
        do {
            return .read(try ArcSidebar.parse(Data(contentsOf: sidebar)))
        } catch {
            return .unreadable("Arc's sidebar file couldn't be read: \(error.localizedDescription)")
        }
    }

    /// Reads Arc's files only. Without its spaces file, Arc's profiles still bring history,
    /// bookmarks and sign-ins, one Koru profile each.
    private static func readArc() throws -> ImportedBrowser {
        let found = chromiumProfiles(.arc)
        let contents: ArcSidebar.Contents
        switch arcSidebar() {
        case .read(let read): contents = read
        case .missing where found.isEmpty: throw Failure.notInstalled(.arc)
        case .unreadable(let reason) where found.isEmpty: throw Failure.unreadable(reason)
        case .missing, .unreadable: contents = .empty
        }
        let names = Dictionary(found.map { ($0.folder, $0.name) }, uniquingKeysWith: { a, _ in a })
        let folders = ArcSidebar.profileFolders(contents, onDisk: found.map(\.folder))
        let profiles = folders.map { folder in
            var profile = chromiumProfile(.arc, folder: folder, name: names[folder] ?? folder)
            profile.favorites = contents.favorites[folder] ?? []
            return profile
        }
        return ImportedBrowser(source: .arc, spaces: contents.spaces, profiles: profiles)
    }

    /// Chrome, Dia, Brave, Edge or Vivaldi: each profile with its bookmarks and history.
    private static func readChromium(_ source: ImportSource) throws -> ImportedBrowser {
        let profiles = chromiumProfiles(source)
        guard !profiles.isEmpty else { throw Failure.notInstalled(source) }
        return ImportedBrowser(source: source, profiles: profiles.map { chromiumProfile(source, folder: $0.folder, name: $0.name) })
    }

    /// The folder holding the browser's profile folders: the first candidate with a `Local State`.
    static func userData(_ source: ImportSource) -> URL? {
        let candidates = source.chromiumUserDataCandidates.map(url)
        return candidates.first { exists($0.appendingPathComponent("Local State")) } ?? candidates.first
    }

    private static func readSafari() throws -> ImportedBrowser {
        let folder = url(ImportSource.safari.dataFolder)
        guard exists(folder) else { throw Failure.notInstalled(.safari) }
        let bookmarksFile = folder.appendingPathComponent("Bookmarks.plist")
        guard let plist = try? Data(contentsOf: bookmarksFile) else { throw Failure.needsFullDiskAccess }
        let bookmarks = (try? SafariData.bookmarks(plist: plist)) ?? []
        var history: [HistoryEntry] = []
        let historyFile = folder.appendingPathComponent("History.db")
        if exists(historyFile) {
            try? SQLiteSnapshot.reading(historyFile) { db in
                try db.rows("""
                    SELECT i.url, v.title, i.visit_count, MAX(v.visit_time) FROM history_items i
                    JOIN history_visits v ON v.history_item = i.id GROUP BY i.id ORDER BY 4 DESC LIMIT \(historyLimit)
                    """) { row in
                    if let entry = SafariData.historyEntry(url: row.string(0), title: row.string(1),
                                                           visitCount: Int(row.int(2)), lastVisit: row.double(3)) {
                        history.append(entry)
                    }
                }
            }
        }
        let profile = ImportedProfile(folder: "Safari", name: "Safari", bookmarks: bookmarks, history: history)
        return ImportedBrowser(source: .safari, profiles: [profile])
    }

    /// Profile folders and names from Chromium's `Local State`; just "Default" if it can't be read.
    static func chromiumProfiles(_ source: ImportSource) -> [(folder: String, name: String)] {
        guard let userData = userData(source) else { return [] }
        if let data = try? Data(contentsOf: userData.appendingPathComponent("Local State")),
           let profiles = try? ChromiumData.profiles(localState: data), !profiles.isEmpty {
            return profiles.filter { exists(userData.appendingPathComponent($0.folder)) }
        }
        return exists(userData.appendingPathComponent("Default")) ? [("Default", source.displayName)] : []
    }

    private static func chromiumProfile(_ source: ImportSource, folder: String, name: String) -> ImportedProfile {
        var profile = ImportedProfile(folder: folder, name: name)
        guard let dir = userData(source)?.appendingPathComponent(folder, isDirectory: true) else { return profile }
        if let data = try? Data(contentsOf: dir.appendingPathComponent("Bookmarks")) {
            profile.bookmarks = (try? ChromiumData.bookmarks(data)) ?? []
        }
        let historyFile = dir.appendingPathComponent("History")
        if exists(historyFile) {
            try? SQLiteSnapshot.reading(historyFile) { db in
                try db.rows("SELECT url, title, visit_count, last_visit_time FROM urls WHERE hidden = 0 ORDER BY last_visit_time DESC LIMIT \(historyLimit)") { row in
                    if let entry = ChromiumData.historyEntry(url: row.string(0), title: row.string(1),
                                                             visitCount: Int(row.int(2)), lastVisitTime: row.int(3)) {
                        profile.history.append(entry)
                    }
                }
            }
        }
        return profile
    }

    // MARK: Sign-ins

    /// The cookies of each of the browser's profile folders named. For Chrome and Arc this reads
    /// the Keychain once, so macOS asks the person once. Expired cookies are left out.
    public static func cookies(_ source: ImportSource, folders: [String], now: Date = Date()) throws -> [String: [ImportedCookie]] {
        switch source {
        case .firefox, .zen:
            return firefoxCookies(source, folders: folders, now: now)
        case .orion:
            return try orionCookies(folders: folders, now: now)
        case .safari:
            let candidates = ["Library/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies",
                              "Library/Cookies/Cookies.binarycookies"].map(url)
            guard let file = candidates.first(where: exists) else { return [:] }
            guard let data = try? Data(contentsOf: file) else { throw Failure.needsFullDiskAccess }
            let cookies = try SafariData.cookies(binaryCookies: data).filter { $0.isUsable(at: now) }
            return Dictionary(uniqueKeysWithValues: folders.map { ($0, cookies) })
        case .arc, .chrome, .dia, .brave, .edge, .vivaldi:
            guard let userData = userData(source) else { return [:] }
            let key = try ChromiumCookieKey(source: source)
            var result: [String: [ImportedCookie]] = [:]
            for folder in folders {
                let dir = userData.appendingPathComponent(folder, isDirectory: true)
                let file = [dir.appendingPathComponent("Network/Cookies"), dir.appendingPathComponent("Cookies")].first(where: exists)
                guard let file else { continue }
                result[folder] = try chromiumCookies(file, key: key).filter { $0.isUsable(at: now) }
            }
            return result
        }
    }

    private static func chromiumCookies(_ file: URL, key: ChromiumCookieKey) throws -> [ImportedCookie] {
        try SQLiteSnapshot.reading(file) { db in
            var version = 0
            try? db.rows("SELECT value FROM meta WHERE key = 'version'") { version = Int($0.string(0)) ?? 0 }
            var cookies: [ImportedCookie] = []
            let columns = "host_key, name, value, encrypted_value, path, expires_utc, is_secure, is_httponly, samesite"
            let read: (SQLiteSnapshot.Row) -> Void = { row in
                let decrypted = row.string(2).isEmpty ? key.decrypt(row.data(3)) : nil
                guard let value = ChromiumData.cookieValue(plain: row.string(2), decrypted: decrypted, databaseVersion: version) else { return }
                cookies.append(ChromiumData.cookie(host: row.string(0), name: row.string(1), value: value, path: row.string(4),
                                                   expiresUTC: row.int(5), isPersistent: row.int(9) != 0, isSecure: row.int(6) != 0,
                                                   isHTTPOnly: row.int(7) != 0, sameSite: Int(row.int(8))))
            }
            // Older databases call "is_persistent" "has_expires".
            do {
                try db.rows("SELECT \(columns), is_persistent FROM cookies", read)
            } catch {
                cookies.removeAll()
                try db.rows("SELECT \(columns), has_expires FROM cookies", read)
            }
            return cookies
        }
    }
}
