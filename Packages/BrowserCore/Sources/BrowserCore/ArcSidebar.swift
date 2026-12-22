import Foundation

/// Reads Arc's `StorableSidebar.json`: spaces, their pinned tabs with nested folders, their open
/// tabs, and the favorites of each Arc profile. Arc keeps lists as flat arrays where an id
/// is followed by its object; items point at their parent and list their children in order.
public enum ArcSidebar {
    public enum ParseError: Error, Equatable, Sendable { case notArcSidebar }

    public struct Contents: Equatable, Sendable {
        public var spaces: [ImportedSpace]
        /// Favorites (Arc's top grid) by Chromium profile folder, "Default" for the main profile.
        public var favorites: [String: [ImportedPage]]

        public init(spaces: [ImportedSpace], favorites: [String: [ImportedPage]]) {
            self.spaces = spaces
            self.favorites = favorites
        }

        /// No spaces file: Arc's profiles on disk still bring their history, bookmarks and sign-ins.
        public static let empty = Contents(spaces: [], favorites: [:])
    }

    /// The Arc profile folders an import reads, in order: those the spaces and favorites use or,
    /// with no spaces file, every profile folder found on disk.
    public static func profileFolders(_ contents: Contents, onDisk: [String]) -> [String] {
        let fromSidebar = contents.spaces.map(\.profileFolder) + contents.favorites.keys.sorted()
        var folders: [String] = []
        for folder in (fromSidebar.isEmpty ? onDisk : fromSidebar) where !folders.contains(folder) {
            folders.append(folder)
        }
        return folders
    }

    public static func parse(_ data: Data) throws -> Contents {
        guard let root = try? ChromiumData.object(data) else { throw ParseError.notArcSidebar }
        if let sidebar = root["sidebar"] as? [String: Any],
           let containers = sidebar["containers"] as? [Any],
           let container = containers.lazy.compactMap({ $0 as? [String: Any] }).first(where: { $0["spaces"] != nil }) {
            return read(spaces: objects(container["spaces"]), items: objects(container["items"]),
                        topApps: container["topAppsContainerIDs"] as? [Any] ?? [])
        }
        // Newer builds keep the same objects in a sync state, each wrapped in "value".
        if let sync = root["sidebarSyncState"] as? [String: Any] {
            let container = (sync["container"] as? [String: Any])?["value"] as? [String: Any] ?? [:]
            var spaces = objects(sync["spaceModels"])
            if let order = container["orderedSpaceIDs"] as? [String] {
                let byID = Dictionary(spaces.compactMap { s in (s["id"] as? String).map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
                spaces = order.compactMap { byID[$0] }
            }
            return read(spaces: spaces, items: objects(sync["items"]), topApps: container["topAppsContainerIDs"] as? [Any] ?? [])
        }
        throw ParseError.notArcSidebar
    }

    /// The objects of one of Arc's flat arrays, skipping the ids between them.
    static func objects(_ value: Any?) -> [[String: Any]] {
        (value as? [Any] ?? []).compactMap { element in
            guard let object = element as? [String: Any] else { return nil }
            return object["value"] as? [String: Any] ?? object
        }
    }

    private static func read(spaces rawSpaces: [[String: Any]], items rawItems: [[String: Any]], topApps: [Any]) -> Contents {
        let tree = ItemTree(rawItems)
        var unnamed = 0
        let spaces = rawSpaces.map { space -> ImportedSpace in
            var name = (space["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if name.isEmpty {
                unnamed += 1
                name = "Space \(unnamed)"
            }
            let containers = pairs(space["newContainerIDs"] as? [Any] ?? space["containerIDs"] as? [Any] ?? [])
            let pinned = containers.first { $0.key == "pinned" }.map { tree.pages(under: $0.id) } ?? []
            let open = containers.first { $0.key == "unpinned" }.map { tree.pages(under: $0.id) } ?? []
            return ImportedSpace(name: name, profileFolder: profileFolder(space["profile"]), pinned: pinned, open: open)
        }
        var favorites: [String: [ImportedPage]] = [:]
        for pair in pairs(topApps) {
            let folder = pair.key == "default" ? "Default" : profileFolder(pair.value.map { ["custom": $0] as [String: Any] })
            favorites[folder, default: []] += tree.pages(under: pair.id).map { page in
                var page = page
                page.folder = []
                return page
            }
        }
        return Contents(spaces: spaces, favorites: favorites)
    }

    /// Arc's (kind, id) pairs: `[{"pinned": {}}, "ID", ...]`, or the older `["pinned", "ID", ...]`.
    static func pairs(_ list: [Any]) -> [(key: String, value: Any?, id: String)] {
        var result: [(key: String, value: Any?, id: String)] = []
        var index = 0
        while index + 1 < list.count {
            defer { index += 2 }
            guard let id = list[index + 1] as? String else { continue }
            if let key = list[index] as? String {
                result.append((key, nil, id))
            } else if let object = list[index] as? [String: Any], let key = object.keys.min() {
                result.append((key, object[key], id))
            }
        }
        return result
    }

    /// The Chromium profile folder a space or the favorites use: `{"default": true}` is "Default",
    /// `{"custom": {"_0": {"directoryBasename": "Profile 1"}}}` is "Profile 1". A name that isn't
    /// a plain folder name ("../..") is "Default" too.
    static func profileFolder(_ value: Any?) -> String {
        guard let profile = value as? [String: Any],
              let custom = profile["custom"] as? [String: Any],
              let inner = custom["_0"] as? [String: Any],
              let folder = inner["directoryBasename"] as? String,
              ChromiumData.isProfileFolder(folder) else { return "Default" }
        return folder
    }
}

/// Arc's items by id, to walk a container's children in order.
private struct ItemTree {
    private var items: [String: [String: Any]] = [:]
    private var childrenByParent: [String: [String]] = [:]

    init(_ raw: [[String: Any]]) {
        for item in raw {
            guard let id = item["id"] as? String else { continue }
            items[id] = item
            if let parent = item["parentID"] as? String { childrenByParent[parent, default: []].append(id) }
        }
    }

    /// The tabs under an item, depth first, each with the folders between it and the item.
    func pages(under id: String) -> [ImportedPage] {
        var pages: [ImportedPage] = []
        var visited: Set<String> = [id]
        walk(id, folder: [], depth: 0, visited: &visited, into: &pages)
        return pages
    }

    private func children(of id: String) -> [String] {
        // The parent's own list holds the order; items that only name their parent come after.
        let listed = items[id]?["childrenIds"] as? [String] ?? []
        // A set: a hostile file with thousands of children on both sides would be quadratic.
        let listedSet = Set(listed)
        let extra = (childrenByParent[id] ?? []).filter { !listedSet.contains($0) }
        return listed + extra
    }

    private func walk(_ id: String, folder: [String], depth: Int, visited: inout Set<String>, into pages: inout [ImportedPage]) {
        guard depth < ChromiumData.maxDepth else { return }
        for child in children(of: id) where visited.insert(child).inserted {
            guard let item = items[child] else { continue }
            let data = item["data"] as? [String: Any] ?? [:]
            let title = (item["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let tab = data["tab"] as? [String: Any] {
                guard let url = BrowserImport.webURL(tab["savedURL"] as? String) else { continue }
                let saved = tab["savedTitle"] as? String ?? ""
                pages.append(ImportedPage(url: url, title: title.isEmpty ? saved : title, folder: folder, customTitle: title.isEmpty ? nil : title))
            } else if data["list"] != nil {
                walk(child, folder: folder + [title.isEmpty ? "Folder" : title], depth: depth + 1, visited: &visited, into: &pages)
            } else if data["splitView"] != nil || data["tabGroup"] != nil {
                // Tabs shown side by side in Arc stay together, in the same folder.
                walk(child, folder: folder, depth: depth + 1, visited: &visited, into: &pages)
            }
        }
    }
}
