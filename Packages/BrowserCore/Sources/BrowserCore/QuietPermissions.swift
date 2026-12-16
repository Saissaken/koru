import Foundation

/// Whether a page's request follows a click or a key press in it, like the web's "transient
/// activation". Requests without one are the ones sites make as soon as they load.
public enum UserActivation {
    /// How long a click or key press counts, in seconds. Chrome uses 5 seconds too.
    public static let duration: TimeInterval = 5

    public static func isActive(lastInput: Date?, now: Date = Date()) -> Bool {
        guard let lastInput else { return false }
        let age = now.timeIntervalSince(lastInput)
        return age >= 0 && age <= duration
    }
}

/// Requests for location or notifications made without a click, waiting behind an icon by the
/// address of their tab. Each waits until you review it, change the site's choice, or the tab
/// leaves the site or closes; then it gets an answer.
public struct QuietPermissionQueue: Equatable, Sendable {
    public struct Entry: Equatable, Sendable, Identifiable {
        public let id: UUID
        public let tab: Tab.ID
        public var request: PermissionRequest
        /// The site of the page on screen when it asked; leaving it answers no.
        public var pageSite: String?
    }

    /// At most this many wait per tab; more are refused at once, so a page can't pile them up.
    public static let limitPerTab = 4

    public private(set) var entries: [Entry] = []

    public init() {}

    /// Puts a request in line, or joins the one already waiting for the same thing.
    /// Nil when the tab already has too many waiting: refuse it.
    public mutating func add(_ request: PermissionRequest, tab: Tab.ID, pageSite: String?) -> Entry.ID? {
        let mine = entries.filter { $0.tab == tab }
        if let same = mine.first(where: { $0.request.site == request.site && $0.request.permissions == request.permissions }) {
            return same.id
        }
        guard mine.count < Self.limitPerTab else { return nil }
        let entry = Entry(id: UUID(), tab: tab, request: request, pageSite: pageSite)
        entries.append(entry)
        return entry.id
    }

    /// The latest request waiting in a tab: the one its icon shows.
    public func waiting(in tab: Tab.ID) -> Entry? {
        entries.last { $0.tab == tab }
    }

    public mutating func remove(_ id: Entry.ID) -> Entry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        return entries.remove(at: index)
    }

    /// The tab went to another site (or closed, with `site` nil): its requests are over.
    public mutating func leave(_ tab: Tab.ID, to site: String?) -> [Entry] {
        take { $0.tab == tab && (site == nil || $0.pageSite != site) }
    }

    /// Requests that a remembered choice now answers, with that answer.
    public mutating func settled(by store: SitePermissionStore) -> [(entry: Entry, allowed: Bool)] {
        var answered: [(entry: Entry, allowed: Bool)] = []
        entries.removeAll { entry in
            var asked = entry.request
            asked.hasUserGesture = true
            guard case .decided(let allowed) = asked.outcome(in: store) else { return false }
            answered.append((entry: entry, allowed: allowed))
            return true
        }
        return answered
    }

    private mutating func take(_ matches: (Entry) -> Bool) -> [Entry] {
        let taken = entries.filter(matches)
        entries.removeAll(where: matches)
        return taken
    }
}
