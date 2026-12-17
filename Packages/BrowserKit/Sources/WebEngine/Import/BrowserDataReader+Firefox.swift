import BrowserCore
import Foundation

// Firefox and Zen: `profiles.ini`, then each profile's `places.sqlite` and `cookies.sqlite`.
// Cookies are plain text, so there is no Keychain prompt.
extension BrowserDataReader {
    static func firefoxProfiles(_ source: ImportSource) -> [(folder: String, name: String)] {
        let folder = url(source.dataFolder)
        guard let text = try? String(contentsOf: folder.appendingPathComponent("profiles.ini"), encoding: .utf8) else { return [] }
        return FirefoxData.profiles(ini: text, browserName: source.displayName).filter { exists(folder.appendingPathComponent($0.folder)) }
    }

    static func firefoxInfo(_ source: ImportSource) -> ImportSourceInfo {
        guard exists(url(source.dataFolder).appendingPathComponent("profiles.ini")) else {
            return ImportSourceInfo(source: source, found: false, readable: false)
        }
        let profiles = firefoxProfiles(source)
        return ImportSourceInfo(source: source, found: true, readable: !profiles.isEmpty, profiles: profiles.count,
                                note: profiles.isEmpty ? "\(source.displayName) has no profile to read." : nil)
    }

    static func readFirefox(_ source: ImportSource) throws -> ImportedBrowser {
        let profiles = firefoxProfiles(source)
        guard !profiles.isEmpty else { throw Failure.notInstalled(source) }
        return ImportedBrowser(source: source, profiles: profiles.map { firefoxProfile(source, folder: $0.folder, name: $0.name) })
    }

    private static func firefoxProfile(_ source: ImportSource, folder: String, name: String) -> ImportedProfile {
        var profile = ImportedProfile(folder: folder, name: name)
        let places = url(source.dataFolder).appendingPathComponent(folder).appendingPathComponent("places.sqlite")
        guard exists(places) else { return profile }
        try? SQLiteSnapshot.reading(places) { db in
            var rows: [FirefoxData.BookmarkRow] = []
            try? db.rows("""
                SELECT b.id, b.parent, COALESCE(b.title, ''), p.url, b.position, COALESCE(b.dateAdded, 0) FROM moz_bookmarks b
                LEFT JOIN moz_places p ON p.id = b.fk WHERE b.type IN (1, 2)
                """) { row in
                let address = row.string(3)
                rows.append(FirefoxData.BookmarkRow(id: row.int(0), parent: row.int(1), title: row.string(2),
                                                    url: address.isEmpty ? nil : address, position: row.int(4), dateAdded: row.int(5)))
            }
            profile.bookmarks = FirefoxData.bookmarks(rows)
            try db.rows("""
                SELECT url, title, visit_count, last_visit_date FROM moz_places WHERE hidden = 0 AND last_visit_date IS NOT NULL
                ORDER BY last_visit_date DESC LIMIT \(historyLimit)
                """) { row in
                if let entry = FirefoxData.historyEntry(url: row.string(0), title: row.string(1),
                                                        visitCount: Int(row.int(2)), lastVisitDate: row.int(3)) {
                    profile.history.append(entry)
                }
            }
        }
        return profile
    }

    static func firefoxCookies(_ source: ImportSource, folders: [String], now: Date) -> [String: [ImportedCookie]] {
        var result: [String: [ImportedCookie]] = [:]
        for folder in folders {
            let file = url(source.dataFolder).appendingPathComponent(folder).appendingPathComponent("cookies.sqlite")
            guard exists(file) else { continue }
            // One profile's unreadable file doesn't cost the others their sign-ins.
            result[folder] = try? SQLiteSnapshot.reading(file) { db in
                var cookies: [ImportedCookie] = []
                // Cookies kept apart for a container or a private window carry an origin attribute: leave them out.
                try db.rows("""
                    SELECT host, name, value, path, expiry, isSecure, isHttpOnly, sameSite FROM moz_cookies
                    WHERE originAttributes = ''
                    """) { row in
                    cookies.append(FirefoxData.cookie(host: row.string(0), name: row.string(1), value: row.string(2),
                                                      path: row.string(3), expiry: row.int(4), isSecure: row.int(5) != 0,
                                                      isHTTPOnly: row.int(6) != 0, sameSite: Int(row.int(7))))
                }
                return cookies.filter { $0.isUsable(at: now) }
            }
        }
        return result
    }
}
