import BrowserCore
import Foundation

// Orion: the default profile's bookmarks, Reading List and history, and the WebKit cookie file
// (read like Safari's). Orion's other profiles aren't read yet.
extension BrowserDataReader {
    static func orionFolder() -> URL {
        url(ImportSource.orion.dataFolder).appendingPathComponent(OrionData.profileFolder, isDirectory: true)
    }

    static func orionInfo() -> ImportSourceInfo {
        let folder = orionFolder()
        let found = ["history", "favourites.plist", "reading_list.plist"].contains { exists(folder.appendingPathComponent($0)) }
        return ImportSourceInfo(source: .orion, found: found, readable: found, profiles: found ? 1 : nil)
    }

    static func readOrion() throws -> ImportedBrowser {
        let folder = orionFolder()
        guard orionInfo().found else { throw Failure.notInstalled(.orion) }
        var bookmarks: [ImportedPage] = []
        if let data = try? Data(contentsOf: folder.appendingPathComponent("favourites.plist")) {
            bookmarks += (try? OrionData.bookmarks(plist: data)) ?? []
        }
        if let data = try? Data(contentsOf: folder.appendingPathComponent("reading_list.plist")) {
            bookmarks += (try? OrionData.readingList(plist: data)) ?? []
        }
        var history: [HistoryEntry] = []
        let historyFile = folder.appendingPathComponent("history")
        if exists(historyFile) {
            try? SQLiteSnapshot.reading(historyFile) { db in
                let read: (SQLiteSnapshot.Row) -> Void = { row in
                    if let entry = OrionData.historyEntry(url: row.string(0), title: row.string(1),
                                                          visitCount: Int(row.int(2)), lastVisit: row.double(3)) {
                        history.append(entry)
                    }
                }
                // Kagi shows this join; if the visits table is ever missing, the pages still come over, undated.
                do {
                    try db.rows("""
                        SELECT i.url, i.title, COUNT(v.visit_time), MAX(v.visit_time) FROM history_items i
                        JOIN visits v ON v.history_item_id = i.id GROUP BY i.id ORDER BY 4 DESC LIMIT \(historyLimit)
                        """, read)
                } catch {
                    history.removeAll()
                    try db.rows("SELECT url, title, 1, 0 FROM history_items ORDER BY id DESC LIMIT \(historyLimit)", read)
                }
            }
        }
        let profile = ImportedProfile(folder: OrionData.profileFolder, name: "Orion", bookmarks: bookmarks, history: history)
        return ImportedBrowser(source: .orion, profiles: [profile])
    }

    static func orionCookies(folders: [String], now: Date) throws -> [String: [ImportedCookie]] {
        let file = url(OrionData.cookieFile)
        guard exists(file) else { return [:] }
        guard let data = try? Data(contentsOf: file) else { throw Failure.unreadable("Orion's cookie file couldn't be read.") }
        let cookies = try SafariData.cookies(binaryCookies: data).filter { $0.isUsable(at: now) }
        return Dictionary(uniqueKeysWithValues: folders.map { ($0, cookies) })
    }
}
