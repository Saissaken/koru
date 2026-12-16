import Foundation

/// Sign-ins of their own inside a profile. Tabs in a container share cookies and site data with
/// each other and with nothing else, so two accounts on the same site sit side by side.
public struct TabContainer: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    /// The dot beside its tabs in the sidebar.
    public var color: ProfileColor?

    public init(id: UUID = UUID(), name: String, color: ProfileColor? = nil) {
        self.id = id
        self.name = name
        self.color = color
    }

    private enum CodingKeys: String, CodingKey { case id, name, color }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        // A color this version doesn't know (from a newer Koru) leaves the dot gray, never the list unreadable.
        color = try? c.decodeIfPresent(ProfileColor.self, forKey: .color)
    }
}

/// One profile's containers, in the order they were made.
public struct ContainerList: Codable, Sendable, Equatable {
    public private(set) var containers: [TabContainer]

    public init(containers: [TabContainer] = []) {
        self.containers = containers
    }

    public func container(_ id: TabContainer.ID?) -> TabContainer? {
        guard let id else { return nil }
        return containers.first { $0.id == id }
    }

    /// Finds a container by id or by name, ignoring case.
    public func find(_ key: String) -> TabContainer? {
        let trimmed = key.trimmingCharacters(in: .whitespaces)
        return containers.first { $0.id.uuidString.caseInsensitiveCompare(trimmed) == .orderedSame }
            ?? containers.first { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }
    }

    /// A name not used yet: "Container 1", "Container 2"...
    public func suggestedName(base: String = "Container") -> String {
        let names = Set(containers.map { $0.name.lowercased() })
        var n = containers.count + 1
        while names.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    /// The container `tabs.openInContainer` asked for: an existing one by id or name, or a new one.
    /// A blank key or `new` makes a fresh container with a suggested name; a name nobody has yet
    /// makes a container with that name. Answers whether it was made now.
    public mutating func resolve(_ key: String?, base: String = "Container") -> (container: TabContainer, isNew: Bool) {
        let trimmed = (key ?? "").trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty, trimmed.lowercased() != "new", let found = find(trimmed) {
            return (found, false)
        }
        let isFresh = trimmed.isEmpty || trimmed.lowercased() == "new"
        let name = isFresh ? suggestedName(base: base) : String(trimmed.prefix(TabMenu.maxTabNameLength))
        let container = TabContainer(name: name, color: ProfileColor.suggested(avoiding: containers.map(\.color)) ?? .gray)
        containers.append(container)
        return (container, true)
    }

    @discardableResult
    public mutating func remove(_ id: TabContainer.ID) -> TabContainer? {
        guard let index = containers.firstIndex(where: { $0.id == id }) else { return nil }
        return containers.remove(at: index)
    }
}
