import Foundation

// Orion (Kagi's WebKit browser) keeps its default profile in
// "~/Library/Application Support/Orion/Defaults": bookmarks in `favourites.plist`, the Reading
// List in `reading_list.plist` and history in an SQLite file named `history`. Its cookies are a
// WebKit binary cookie file, read like Safari's. Kagi documents where the files are, not what is
// in them, so the parsing here takes the shapes seen in the wild and skips what it doesn't know.

/// Reads Orion's bookmarks, Reading List and history rows.
public enum OrionData {
    /// The cookie file, relative to the home folder.
    public static let cookieFile = "Library/HTTPStorages/com.kagi.kagimacOS.binarycookies"
    /// The default profile's folder, relative to Orion's data folder.
    public static let profileFolder = "Defaults"

    /// `favourites.plist`: a dictionary of items by id (or a list of them), each with a `title`,
    /// a `type` and, for a bookmark, a `url`. Items may name their folder (`parentId`) and their
    /// place in it (`index`). Folders come out outermost first.
    public static func bookmarks(plist data: Data) throws -> [ImportedPage] {
        let root = try PropertyListSerialization.propertyList(from: data, format: nil)
        var items: [(id: String, item: [String: Any])] = []
        if let dictionary = root as? [String: Any] {
            items = dictionary.compactMap { key, value in (value as? [String: Any]).map { (string($0["id"]) ?? key, $0) } }
        } else if let list = root as? [[String: Any]] {
            // A list is in order already: an item without an index keeps its place.
            items = list.enumerated().map { offset, item in
                var item = item
                if !["index", "position", "order"].contains(where: { item[$0] != nil }) { item["index"] = offset }
                return (string(item["id"]) ?? String(offset), item)
            }
        } else {
            throw SafariData.ParseError.notBookmarks
        }
        let byID = Dictionary(items, uniquingKeysWith: { a, _ in a })
        func parent(_ item: [String: Any]) -> String? {
            ["parentId", "parentID", "parent"].lazy.compactMap { string(item[$0]) }.first
        }
        func index(_ item: [String: Any]) -> Int {
            ["index", "position", "order"].lazy.compactMap { number(item[$0]) }.first ?? 0
        }
        /// Folder names and indexes from the top down to `item`.
        func place(_ item: [String: Any]) -> (names: [String], order: [Int])? {
            var names: [String] = [], order = [index(item)]
            var seen = Set<String>()
            var next = parent(item)
            while let id = next, seen.insert(id).inserted, let folder = byID[id] {
                // A hostile file can chain folders without end: deeper than any real tree, it's left out.
                guard order.count <= SafariData.maxFolderDepth else { return nil }
                if let title = string(folder["title"]), !title.isEmpty { names.insert(title, at: 0) }
                order.insert(index(folder), at: 0)
                next = parent(folder)
            }
            return (names, order)
        }
        let placed: [(page: ImportedPage, order: [Int], id: String)] = items.compactMap { id, item in
            guard let url = BrowserImport.webURL(urlString(item["url"])), let place = place(item) else { return nil }
            let title = string(item["title"]) ?? ""
            return (ImportedPage(url: url, title: title.isEmpty ? url.host ?? url.absoluteString : title, folder: place.names), place.order, id)
        }
        // By place, then by id so the order doesn't depend on the dictionary's.
        return placed.sorted { $0.order == $1.order ? $0.id < $1.id : $0.order.lexicographicallyPrecedes($1.order) }.map(\.page)
    }

    /// `reading_list.plist`: a list of items with a `title` and a `url` that is either a string or
    /// a dictionary holding it under `relative`. They land in a "Reading List" folder, like Safari's.
    public static func readingList(plist data: Data) throws -> [ImportedPage] {
        guard let list = try PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]] else {
            throw SafariData.ParseError.notBookmarks
        }
        return list.compactMap { item in
            guard let url = BrowserImport.webURL(urlString(item["url"])) else { return nil }
            return ImportedPage(url: url, title: string(item["title"]) ?? "", folder: ["Reading List"])
        }
    }

    /// A row of `history_items` with its latest visit. The unit of `visit_time` isn't documented,
    /// so the size of the number decides: microseconds or milliseconds since 1970, seconds since
    /// 1970, or seconds since 2001 like Safari.
    public static func historyEntry(url: String, title: String?, visitCount: Int, lastVisit: Double) -> HistoryEntry? {
        guard let page = BrowserImport.webURL(url) else { return nil }
        return HistoryEntry(url: page, title: title ?? "", lastVisitedAt: date(lastVisit) ?? .distantPast, visitCount: max(visitCount, 1))
    }

    static func date(_ value: Double) -> Date? {
        guard value.isFinite, value > 0 else { return nil }
        switch value {
        case 100_000_000_000_000...: return Date(timeIntervalSince1970: value / 1_000_000)
        case 100_000_000_000...: return Date(timeIntervalSince1970: value / 1000)
        // Seconds since 2001 pass this in 2039; seconds since 1970 passed it in 2008.
        case 1_200_000_000...: return Date(timeIntervalSince1970: value)
        default: return Date(timeIntervalSinceReferenceDate: value)
        }
    }

    private static func string(_ value: Any?) -> String? {
        switch value {
        case let text as String: text
        default: number(value).map(String.init)
        }
    }

    private static func number(_ value: Any?) -> Int? {
        switch value {
        case let number as Int: number
        case let number as Int64: Int(number)
        case let number as NSNumber: number.intValue
        default: nil
        }
    }

    private static func urlString(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let dictionary = value as? [String: Any] { return dictionary["relative"] as? String }
        return nil
    }
}
