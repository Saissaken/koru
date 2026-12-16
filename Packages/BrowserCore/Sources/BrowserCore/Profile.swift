import Foundation

/// A separate identity: its own cookies, sign-ins, tabs and history.
public struct Profile: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    /// SF Symbol shown in the sidebar.
    public var symbol: String

    public init(id: UUID = UUID(), name: String, symbol: String = "person.crop.circle") {
        self.id = id
        self.name = name
        self.symbol = symbol
    }

    public static let symbols = [
        "person.crop.circle", "briefcase", "house", "star", "heart",
        "bolt", "leaf", "graduationcap", "gamecontroller", "flame",
    ]
}

/// The profiles and which one the window shows. There is always at least one.
public struct ProfileList: Codable, Sendable, Equatable {
    public private(set) var profiles: [Profile]
    public private(set) var activeID: Profile.ID

    public init(profiles: [Profile] = []) {
        let list = profiles.isEmpty ? [Profile(name: "Personal")] : profiles
        self.profiles = list
        activeID = list[0].id
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = (try? c.decodeIfPresent([Profile].self, forKey: .profiles)) ?? []
        self.init(profiles: decoded)
        if let id = try? c.decodeIfPresent(Profile.ID.self, forKey: .activeID), profile(id) != nil {
            activeID = id
        }
    }

    public var active: Profile { profile(activeID) ?? profiles[0] }

    public func profile(_ id: Profile.ID) -> Profile? { profiles.first { $0.id == id } }

    /// A name not used yet: "Profile 2", "Profile 3"...
    public func suggestedName(base: String = "Profile") -> String {
        let names = Set(profiles.map(\.name))
        var n = profiles.count + 1
        while names.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    @discardableResult
    public mutating func add(_ profile: Profile, activate: Bool = true) -> Profile.ID {
        profiles.append(profile)
        if activate { activeID = profile.id }
        return profile.id
    }

    public mutating func activate(_ id: Profile.ID) {
        if profile(id) != nil { activeID = id }
    }

    /// Activates by 0-based position (⌃1, ⌃2...).
    public mutating func activate(position: Int) {
        if profiles.indices.contains(position) { activeID = profiles[position].id }
    }

    public mutating func update(_ id: Profile.ID, _ change: (inout Profile) -> Void) {
        guard let i = profiles.firstIndex(where: { $0.id == id }) else { return }
        change(&profiles[i])
        if profiles[i].name.trimmingCharacters(in: .whitespaces).isEmpty { profiles[i].name = suggestedName() }
    }

    /// Moves a profile to a new position; ⌃1…⌃9 follow the new order.
    public mutating func move(_ id: Profile.ID, to destination: Int) {
        guard let from = profiles.firstIndex(where: { $0.id == id }) else { return }
        let profile = profiles.remove(at: from)
        profiles.insert(profile, at: min(max(destination, 0), profiles.endIndex))
    }

    /// Removes a profile. The last one can't be removed.
    @discardableResult
    public mutating func remove(_ id: Profile.ID) -> Profile? {
        guard profiles.count > 1, let i = profiles.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = profiles.remove(at: i)
        if activeID == id { activeID = profiles[max(0, i - 1)].id }
        return removed
    }
}

/// A profile exported to a file, to keep as a backup or move to another Mac.
/// Holds no cookies or passwords: you sign in again after importing.
public struct ProfileBackup: Codable, Sendable, Equatable {
    public static let currentFormat = 1
    public static let fileExtension = "json"

    public var format: Int
    public var exportedAt: Date
    public var profile: Profile
    public var tabs: TabList
    /// Favorites. Optional so older backups still import.
    public var library: ProfileLibrary?

    public init(profile: Profile, tabs: TabList, library: ProfileLibrary? = nil, exportedAt: Date = Date()) {
        format = Self.currentFormat
        self.exportedAt = exportedAt
        self.profile = profile
        self.tabs = tabs
        self.library = library
    }

    public enum ImportError: Error, Equatable {
        case unreadable
        case newerFormat(Int)
    }

    public static func decode(_ data: Data) throws -> ProfileBackup {
        let backup: ProfileBackup
        do { backup = try JSONDecoder().decode(ProfileBackup.self, from: data) } catch { throw ImportError.unreadable }
        if backup.format > currentFormat { throw ImportError.newerFormat(backup.format) }
        return backup
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// The profile, tabs and favorites to add on import: fresh ids, so importing twice never clashes.
    public func importable(existingNames: Set<String>) -> (Profile, TabList, ProfileLibrary) {
        var name = profile.name
        if existingNames.contains(name) {
            var n = 2
            while existingNames.contains("\(profile.name) \(n)") { n += 1 }
            name = "\(profile.name) \(n)"
        }
        let newProfile = Profile(name: name, symbol: profile.symbol)
        var list = TabList()
        for tab in tabs.tabs {
            list.open(Tab(url: tab.url, title: tab.title, lastActiveAt: tab.lastActiveAt), selecting: false, at: tab.lastActiveAt)
        }
        if let selected = tabs.selectedID.flatMap(tabs.index(of:)), list.tabs.indices.contains(selected) {
            list.select(list.tabs[selected].id, at: tabs.tabs[selected].lastActiveAt)
        }
        // Old tab ids become new ones, so each favorite keeps its own tab.
        let newIDs = Dictionary(zip(tabs.tabs.map(\.id), list.tabs.map(\.id)), uniquingKeysWith: { first, _ in first })
        let favorites = (library?.favorites ?? []).map { Favorite(url: $0.url, title: $0.title, tabID: $0.tabID.flatMap { newIDs[$0] }) }
        return (newProfile, list, ProfileLibrary(favorites: favorites))
    }
}
