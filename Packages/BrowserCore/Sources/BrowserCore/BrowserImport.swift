import Foundation

// Moving from another browser: Arc (it shuts down on 2026-12-22), Chrome and the other Chromium
// browsers (Dia, Brave, Edge, Vivaldi), Firefox and Zen, Orion and Safari.
// The Mac side reads the files and the Keychain; everything here is pure, so the rules
// that decide what lands where run in tests on Linux.

/// A browser Koru can import from.
public enum ImportSource: String, CaseIterable, Codable, Sendable {
    case arc, chrome, safari, dia, brave, edge, vivaldi, firefox, zen, orion

    public var displayName: String {
        switch self {
        case .arc: "Arc"
        case .chrome: "Google Chrome"
        case .safari: "Safari"
        case .dia: "Dia"
        case .brave: "Brave"
        case .edge: "Microsoft Edge"
        case .vivaldi: "Vivaldi"
        case .firefox: "Firefox"
        case .zen: "Zen"
        case .orion: "Orion"
        }
    }

    /// Built on Chromium: profiles in `Local State`, bookmarks, history and cookies in the same files.
    public var isChromium: Bool { self != .safari && self != .orion && !isFirefox }

    /// Built on Firefox: profiles in `profiles.ini`, history and bookmarks in `places.sqlite`,
    /// cookies in plain text in `cookies.sqlite`.
    public var isFirefox: Bool { self == .firefox || self == .zen }

    /// Chromium browsers keep the key to their cookies in the login Keychain. When the account
    /// isn't found, the reader tries the service alone.
    public var keychainService: String? {
        switch self {
        case .arc: "Arc Safe Storage"
        case .chrome: "Chrome Safe Storage"
        case .safari, .firefox, .zen, .orion: nil
        case .dia: "Dia Safe Storage"
        case .brave: "Brave Safe Storage"
        case .edge: "Microsoft Edge Safe Storage"
        case .vivaldi: "Vivaldi Safe Storage"
        }
    }

    public var keychainAccount: String? {
        switch self {
        case .arc: "Arc"
        case .chrome: "Chrome"
        case .safari, .firefox, .zen, .orion: nil
        case .dia: "Dia"
        case .brave: "Brave"
        case .edge: "Microsoft Edge"
        case .vivaldi: "Vivaldi"
        }
    }

    /// Where its data lives, relative to the home folder.
    public var dataFolder: String {
        switch self {
        case .arc: "Library/Application Support/Arc"
        case .chrome: "Library/Application Support/Google/Chrome"
        case .safari: "Library/Safari"
        case .dia: "Library/Application Support/Dia"
        case .brave: "Library/Application Support/BraveSoftware/Brave-Browser"
        case .edge: "Library/Application Support/Microsoft Edge"
        case .vivaldi: "Library/Application Support/Vivaldi"
        case .firefox: "Library/Application Support/Firefox"
        case .zen: "Library/Application Support/zen"
        case .orion: "Library/Application Support/Orion"
        }
    }

    /// The folders that may hold Chromium's profile folders ("Default", "Profile 1"...), most
    /// likely first: Arc and Dia keep them in "User Data", the others in the data folder itself.
    public var chromiumUserDataCandidates: [String] {
        guard isChromium else { return [] }
        let userData = dataFolder + "/User Data"
        switch self {
        case .arc: return [userData]
        case .dia: return [userData, dataFolder]
        default: return [dataFolder]
        }
    }

    /// The first of `chromiumUserDataCandidates`, for callers that don't look on disk.
    public var chromiumUserData: String? { chromiumUserDataCandidates.first }

    /// Reads a browser's name as `import.fromBrowser` takes it: its id or its name, ignoring case.
    public init?(argument: String) {
        let key = argument.trimmingCharacters(in: .whitespaces).lowercased()
        guard let match = Self.allCases.first(where: { $0.rawValue == key || $0.displayName.lowercased() == key }) else { return nil }
        self = match
    }
}

/// A page from the other browser: a pinned tab, an open tab, a favorite or a bookmark.
public struct ImportedPage: Equatable, Hashable, Codable, Sendable {
    public var url: URL
    public var title: String
    /// Folders it sits in, outermost first. Empty at the top level.
    public var folder: [String]
    /// When it was added, for bookmarks; nil when unknown.
    public var addedAt: Date?
    /// The name the person gave the tab in the other browser; nil when it only has the page's title.
    public var customTitle: String?

    public init(url: URL, title: String, folder: [String] = [], addedAt: Date? = nil, customTitle: String? = nil) {
        self.url = url
        self.title = title
        self.folder = folder
        self.addedAt = addedAt
        self.customTitle = customTitle
    }
}

/// An Arc space: its pinned tabs, with their folders, and its open tabs.
public struct ImportedSpace: Equatable, Sendable {
    public var name: String
    /// The Chromium profile folder ("Default", "Profile 1") whose sign-ins and history it uses.
    public var profileFolder: String
    public var pinned: [ImportedPage]
    public var open: [ImportedPage]

    public init(name: String, profileFolder: String = "Default", pinned: [ImportedPage] = [], open: [ImportedPage] = []) {
        self.name = name
        self.profileFolder = profileFolder
        self.pinned = pinned
        self.open = open
    }
}

/// One profile of the other browser, with what Koru takes from it besides tabs and cookies.
public struct ImportedProfile: Equatable, Sendable {
    /// The folder name, like "Default"; for Safari, "Safari".
    public var folder: String
    public var name: String
    public var favorites: [ImportedPage]
    public var bookmarks: [ImportedPage]
    public var history: [HistoryEntry]

    public init(folder: String, name: String, favorites: [ImportedPage] = [], bookmarks: [ImportedPage] = [], history: [HistoryEntry] = []) {
        self.folder = folder
        self.name = name
        self.favorites = favorites
        self.bookmarks = bookmarks
        self.history = history
    }
}

/// A cookie read from the other browser, ready to hand to WebKit. Values never leave the Mac
/// and never appear in a command's result.
public struct ImportedCookie: Equatable, Sendable {
    public enum SameSite: String, Sendable { case lax, strict, none }

    public var domain: String
    public var name: String
    public var value: String
    public var path: String
    /// Nil for a cookie that lasts until the browser quits.
    public var expires: Date?
    public var isSecure: Bool
    public var isHTTPOnly: Bool
    public var sameSite: SameSite?

    public init(domain: String, name: String, value: String, path: String = "/", expires: Date? = nil,
                isSecure: Bool = false, isHTTPOnly: Bool = false, sameSite: SameSite? = nil) {
        self.domain = domain
        self.name = name
        self.value = value
        self.path = path.isEmpty ? "/" : path
        self.expires = expires
        self.isSecure = isSecure
        self.isHTTPOnly = isHTTPOnly
        self.sameSite = sameSite
    }

    /// Whether it's still worth importing: not expired, and with a domain and a name.
    public func isUsable(at date: Date = Date()) -> Bool {
        guard !domain.isEmpty, !name.isEmpty else { return false }
        if let expires { return expires > date }
        return true
    }

    /// The site it belongs to, without a leading dot.
    public var site: String { domain.hasPrefix(".") ? String(domain.dropFirst()) : domain }
}

/// Everything read from one browser, before it becomes Koru profiles.
public struct ImportedBrowser: Equatable, Sendable {
    public var source: ImportSource
    /// Arc only. Chrome and Safari have none.
    public var spaces: [ImportedSpace]
    public var profiles: [ImportedProfile]

    public init(source: ImportSource, spaces: [ImportedSpace] = [], profiles: [ImportedProfile] = []) {
        self.source = source
        self.spaces = spaces
        self.profiles = profiles
    }

    public func profile(_ folder: String) -> ImportedProfile? { profiles.first { $0.folder == folder } }
}

/// How Arc's spaces arrive in Koru.
public enum SpaceMapping: String, CaseIterable, Codable, Sendable {
    /// Each space becomes a Koru profile with its own tabs (Koru's profiles are like Arc's spaces, with separate sign-ins).
    case profiles
    /// One Koru profile per Arc profile; each space becomes a folder of tabs in it.
    case folders
}

/// A Koru profile to create from an import, with the files it starts with.
public struct PlannedProfile: Equatable, Sendable {
    public var name: String
    public var symbol: String
    /// The other browser's profile folder whose cookies go into this profile.
    public var sourceFolder: String
    public var tabs: TabList
    public var library: ProfileLibrary
    public var history: BrowsingHistory

    public var tabCount: Int { tabs.tabs.count }
}

/// What an import will create, decided before anything is written.
public struct ImportPlan: Equatable, Sendable {
    public var source: ImportSource
    public var profiles: [PlannedProfile]

    public var isEmpty: Bool {
        profiles.allSatisfy { $0.tabs.isEmpty && $0.library.favorites.isEmpty && $0.library.bookmarks.isEmpty && $0.history.entries.isEmpty }
    }

    /// One line for people and agents: what was brought over. Never cookie values.
    public func summary(signInSites: Int?) -> String {
        let tabs = profiles.reduce(0) { $0 + $1.tabCount }
        let favorites = profiles.reduce(0) { $0 + $1.library.favorites.count }
        let bookmarks = profiles.reduce(0) { $0 + $1.library.bookmarks.count }
        let pages = profiles.reduce(0) { $0 + $1.history.entries.count }
        let names = profiles.map(\.name).joined(separator: ", ")
        var parts = ["\(tabs) tabs", "\(favorites) favorites", "\(bookmarks) bookmarks", "\(pages) pages of history"]
        if let signInSites { parts.append("sign-ins for \(signInSites) sites") }
        let kind = profiles.count == 1 ? "profile" : "profiles"
        return "Imported from \(source.displayName) into \(profiles.count) \(kind) (\(names)): " + parts.joined(separator: ", ") + "."
    }
}

public enum BrowserImport {
    /// Folders are shown as one label, outermost first.
    public static let folderSeparator = " / "

    /// Decides the Koru profiles an import creates. Names already taken get " (Arc)" and then a number.
    public static func plan(_ browser: ImportedBrowser, spaces mapping: SpaceMapping = .profiles,
                            existingNames: Set<String> = [], now: Date = Date()) -> ImportPlan {
        var names = existingNames
        func uniqueName(_ base: String) -> String {
            let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
            let start = trimmed.isEmpty ? browser.source.displayName : trimmed
            var name = start
            if names.contains(name) { name = "\(start) (\(browser.source.displayName))" }
            var n = 2
            let stem = name
            while names.contains(name) {
                name = "\(stem) \(n)"
                n += 1
            }
            names.insert(name)
            return name
        }

        var planned: [PlannedProfile] = []
        if browser.spaces.isEmpty || browser.source != .arc {
            for profile in browser.profiles {
                planned.append(make(name: uniqueName(profile.name), symbol: symbol(at: planned.count), source: profile,
                                    now: now))
            }
        } else if mapping == .profiles {
            for space in browser.spaces {
                let source = browser.profile(space.profileFolder) ?? ImportedProfile(folder: space.profileFolder, name: space.name)
                planned.append(make(name: uniqueName(space.name), symbol: symbol(at: planned.count), source: source,
                                    pinned: space.pinned, open: space.open, now: now))
            }
        } else {
            let folders = orderedUnique(browser.spaces.map(\.profileFolder))
            for folder in folders {
                let source = browser.profile(folder) ?? ImportedProfile(folder: folder, name: browser.source.displayName)
                let spaces = browser.spaces.filter { $0.profileFolder == folder }
                func filed(_ pages: KeyPath<ImportedSpace, [ImportedPage]>) -> [ImportedPage] {
                    spaces.flatMap { space in
                        space[keyPath: pages].map { page in
                            var page = page
                            page.folder.insert(space.name, at: 0)
                            return page
                        }
                    }
                }
                let base = folders.count == 1 ? browser.source.displayName : source.name
                planned.append(make(name: uniqueName(base), symbol: symbol(at: planned.count), source: source,
                                    pinned: filed(\.pinned), open: filed(\.open), openFolders: Set(spaces.compactMap { folderLabel([$0.name]) }), now: now))
            }
        }
        return ImportPlan(source: browser.source, profiles: planned)
    }

    /// `pinned` pages become pinned tabs, so Clean Up and the Archive never take them; `open` ones,
    /// everyday tabs. Folders arrive collapsed, except `openFolders`.
    private static func make(name: String, symbol: String, source: ImportedProfile, pinned: [ImportedPage] = [], open: [ImportedPage] = [],
                             openFolders: Set<String> = [], now: Date) -> PlannedProfile {
        // Tabs keep the other browser's order.
        var seen = Set<String>()
        func tab(_ page: ImportedPage, isPinned: Bool) -> Tab? {
            guard isWebPage(page.url) else { return nil }
            let key = page.folder.joined(separator: folderSeparator) + "\n" + page.url.absoluteString
            guard seen.insert(key).inserted else { return nil }
            return Tab(url: page.url, title: page.title, lastActiveAt: now, folder: folderLabel(page.folder),
                       customTitle: page.customTitle, pinnedURL: isPinned ? page.url : nil)
        }
        let tabs = pinned.compactMap { tab($0, isPinned: true) } + open.compactMap { tab($0, isPinned: false) }
        // On screen: the first tab that was open, so no collapsed folder has to show one of its own.
        let selected = tabs.first { !$0.isPinned } ?? tabs.first { $0.folder == nil } ?? tabs.first
        var list = TabList(tabs: tabs, selectedID: selected?.id)
        list.folders = list.allFolders.map { TabFolder(name: $0.name, isCollapsed: !openFolders.contains($0.name)) }
        var library = ProfileLibrary(favorites: [])
        for favorite in source.favorites where isWebPage(favorite.url) {
            library.addFavorite(url: favorite.url, title: favorite.title)
        }
        library.addBookmarks(source.bookmarks.filter { isWebPage($0.url) }.map {
            Bookmark(url: $0.url, title: $0.title, folder: folderLabel($0.folder), addedAt: $0.addedAt)
        })
        var history = BrowsingHistory()
        history.merge(source.history)
        // Bookmarks are pages you know: ⌘T finds them like visited pages.
        history.merge(library.bookmarks.map { HistoryEntry(url: $0.url, title: $0.title, lastVisitedAt: $0.addedAt ?? .distantPast, visitCount: 1) })
        return PlannedProfile(name: name, symbol: symbol, sourceFolder: source.folder, tabs: list, library: library, history: history)
    }

    static func folderLabel(_ path: [String]) -> String? {
        let parts = path.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: folderSeparator)
    }

    /// An http or https address with a host; nil for anything else.
    static func webURL(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), isWebPage(url), url.host?.isEmpty == false else { return nil }
        return url
    }

    static func isWebPage(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    private static func symbol(at index: Int) -> String { Profile.symbols[index % Profile.symbols.count] }

    private static func orderedUnique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }

    /// Whether a Koru profile is still as it came: no tabs, favorites, bookmarks or history.
    /// The first imported profile takes its place instead of sitting beside an empty one.
    public static func isUntouched(tabs: TabList, library: ProfileLibrary, history: BrowsingHistory) -> Bool {
        tabs.isEmpty && library.favorites.isEmpty && library.bookmarks.isEmpty && history.entries.isEmpty
    }
}

/// What `import.sources` returns: which browsers are on this Mac and what they hold.
public struct ImportSourceInfo: Codable, Equatable, Sendable {
    public var source: ImportSource
    public var name: String
    /// Its data folder exists.
    public var found: Bool
    /// Koru may read it. False for Safari until Koru has Full Disk Access.
    public var readable: Bool
    public var spaces: Int?
    public var profiles: Int?
    public var note: String?

    public init(source: ImportSource, found: Bool, readable: Bool, spaces: Int? = nil, profiles: Int? = nil, note: String? = nil) {
        self.source = source
        name = source.displayName
        self.found = found
        self.readable = readable
        self.spaces = spaces
        self.profiles = profiles
        self.note = note
    }
}

/// Whether the sidebar still offers to import: until you import or close the card.
public struct ImportOfferState: Codable, Equatable, Sendable {
    public var dismissed = false
    public var imported: [ImportSource] = []
    /// Arc's pinned tabs are pinned here too: imported that way, or put right after an older import
    /// (`ArcPinRepair`). Nil in files from before that existed.
    public var arcPinsKept: Bool?

    /// An import from Arc that came before its pinned tabs stayed pinned.
    public var needsArcPins: Bool { imported.contains(.arc) && arcPinsKept != true }

    public init(dismissed: Bool = false, imported: [ImportSource] = []) {
        self.dismissed = dismissed
        self.imported = imported
    }

    /// The browsers to offer: found, holding something, not imported yet. Arc comes first.
    public func offer(from sources: [ImportSourceInfo]) -> [ImportSourceInfo] {
        guard !dismissed else { return [] }
        return sources.filter { $0.found && !imported.contains($0.source) }
    }
}
