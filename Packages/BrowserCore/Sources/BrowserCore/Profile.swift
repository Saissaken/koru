import Foundation

/// A separate identity: its own cookies, sign-ins, tabs and history.
public struct Profile: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    /// SF Symbol shown in the sidebar.
    public var symbol: String
    /// Tints the sidebar glass while this profile is on screen. Nil: no tint.
    public var color: ProfileColor?
    /// The proxy this profile's pages and containers go through. Nil: the Mac's own network settings.
    public var proxy: ProfileProxy?

    public init(id: UUID = UUID(), name: String, symbol: String = "person.crop.circle", color: ProfileColor? = nil) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
    }

    private enum CodingKeys: String, CodingKey { case id, name, symbol, color, proxy }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        symbol = try c.decode(String.self, forKey: .symbol)
        // A color this version doesn't know (from a newer Koru) leaves the profile untinted, never unreadable.
        color = try? c.decodeIfPresent(ProfileColor.self, forKey: .color)
        proxy = try? c.decodeIfPresent(ProfileProxy.self, forKey: .proxy)
    }

    public static let symbols = [
        "person.crop.circle", "briefcase", "house", "star", "heart",
        "bolt", "leaf", "graduationcap", "gamecontroller", "flame",
    ]

    /// The symbol of a profile made for agents.
    public static let agentSymbol = "sparkles"

}

/// The profiles and which one the window shows. There is always at least one.
public struct ProfileList: Codable, Sendable, Equatable {
    public private(set) var profiles: [Profile]
    public private(set) var activeID: Profile.ID
    /// The profile agents work in. Nil: they work in the active profile, with its sign-ins.
    public private(set) var agentProfileID: Profile.ID?

    public init(profiles: [Profile] = []) {
        let list = profiles.isEmpty ? [Profile(name: "Personal")] : profiles
        self.profiles = list
        activeID = list[0].id
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // A list with no profiles, or one that can't be read, fails as a whole: the store sets the
        // file aside and the app rebuilds the list from the profile folders, so none is left behind.
        let decoded = try c.decode([Profile].self, forKey: .profiles)
        guard !decoded.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .profiles, in: c, debugDescription: "No profiles.")
        }
        self.init(profiles: decoded)
        if let id = try? c.decodeIfPresent(Profile.ID.self, forKey: .activeID), profile(id) != nil {
            activeID = id
        }
        if let id = try? c.decodeIfPresent(Profile.ID.self, forKey: .agentProfileID), profile(id) != nil {
            agentProfileID = id
        }
    }

    public var active: Profile { profile(activeID) ?? profiles[0] }

    public func profile(_ id: Profile.ID) -> Profile? { profiles.first { $0.id == id } }

    /// Where agents' commands run: the agent profile, or the active one when none is set.
    public var agentWorkspaceID: Profile.ID { agentProfileID ?? activeID }

    /// Whether agents work in a profile of their own, apart from the one on screen.
    public var agentsWorkApart: Bool { agentWorkspaceID != activeID }

    /// Sets the profile agents use. Nil, or an unknown id, means the active profile.
    public mutating func setAgentProfile(_ id: Profile.ID?) {
        agentProfileID = id.flatMap { profile($0) != nil ? $0 : nil }
    }

    /// The profile `step` places from the active one (1 next, -1 previous), or nil past either end.
    /// The sidebar swipe and ⌥⌘← / ⌥⌘→ stop at the ends, like Arc's spaces.
    public func neighbor(_ step: Int) -> Profile? {
        guard let index = profiles.firstIndex(where: { $0.id == activeID }) else { return nil }
        let target = index + step
        return step != 0 && profiles.indices.contains(target) ? profiles[target] : nil
    }

    /// Finds a profile by id or by name, ignoring case.
    public func find(_ key: String) -> Profile? {
        profiles.first { $0.id.uuidString.caseInsensitiveCompare(key) == .orderedSame }
            ?? profiles.first { $0.name.localizedCaseInsensitiveCompare(key) == .orderedSame }
    }

    /// The profiles to start with when Profiles.json is missing or can't be read: one per profile
    /// folder already on disk (named by its id), so their tabs, history and sign-ins come back
    /// under new names, instead of a fresh "Personal" that leaves them all behind. Which one was
    /// the agents' is lost, so agents get a new empty profile and never the user's sign-ins.
    public static func recovered(folderNames: [String]) -> ProfileList {
        let ids = Set(folderNames.compactMap(UUID.init(uuidString:))).sorted { $0.uuidString < $1.uuidString }
        guard !ids.isEmpty else { return ProfileList() }
        var list = ProfileList(profiles: ids.enumerated().map { index, id in
            Profile(id: id, name: index == 0 ? "Personal" : "Profile \(index + 1)")
        })
        let agents = Profile(name: list.suggestedAgentProfileName(), symbol: Profile.agentSymbol)
        list.add(agents, activate: false)
        list.setAgentProfile(agents.id)
        return list
    }

    /// A name for a new agent profile: "Agents", or "Agents 2" if taken.
    public func suggestedAgentProfileName(base: String = "Agents") -> String {
        let names = Set(profiles.map(\.name))
        guard names.contains(base) else { return base }
        return Self.uniqueName(base, startingAt: 2, notIn: names)
    }

    /// A name typed for a new or renamed profile, without surrounding spaces or line breaks,
    /// or nil when nothing is left, so the caller falls back to `suggestedName()`.
    public static func cleanedName(_ typed: String?) -> String? {
        let name = (typed ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// A name not used yet: "Profile 2", "Profile 3"...
    public func suggestedName(base: String = "Profile") -> String {
        Self.uniqueName(base, startingAt: profiles.count + 1, notIn: Set(profiles.map(\.name)))
    }

    /// "base n" with the first number from `start` that no name in `names` uses.
    public static func uniqueName(_ base: String, startingAt start: Int, notIn names: Set<String>) -> String {
        var n = start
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
        if agentProfileID == id { agentProfileID = nil }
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
        try JSONCoding.pretty().encode(self)
    }

    /// The profile, tabs and favorites to add on import: fresh ids, so importing twice never clashes.
    public func importable(existingNames: Set<String>) -> (Profile, TabList, ProfileLibrary) {
        let name = existingNames.contains(profile.name)
            ? ProfileList.uniqueName(profile.name, startingAt: 2, notIn: existingNames)
            : profile.name
        let newProfile = Profile(name: name, symbol: profile.symbol, color: profile.color)
        var list = TabList()
        for tab in tabs.tabs {
            let copy = Tab(url: tab.url, title: tab.title, lastActiveAt: tab.lastActiveAt, customTitle: tab.customTitle, note: tab.note)
            list.open(copy, selecting: false, at: tab.lastActiveAt)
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

// MARK: - Agent profile

/// What `agents.profile` was asked for.
public enum AgentProfileChoice: Equatable, Sendable {
    /// Agents work in the profile on screen, with its sign-ins.
    case active
    /// A new, empty profile just for agents.
    case new
    /// An existing profile.
    case profile(Profile.ID)

    /// Reads the `profile` argument: `active`, `new`, or a profile id or name. A profile whose
    /// name is "new" or "active" can still be chosen by its id.
    public init?(_ key: String, in list: ProfileList) {
        let trimmed = key.trimmingCharacters(in: .whitespaces)
        switch trimmed.lowercased() {
        case "active", "none", "": self = .active
        case "new": self = .new
        default:
            guard let profile = list.find(trimmed) else { return nil }
            self = .profile(profile.id)
        }
    }

    /// The value to pass back as the `profile` argument.
    public var argument: String {
        switch self {
        case .active: "active"
        case .new: "new"
        case .profile(let id): id.uuidString
        }
    }
}
