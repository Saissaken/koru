import Foundation

/// Keys in the order they were last used, for a cache that keeps at most `limit` of them: using a
/// key past the limit answers the ones least recently used, which the cache then drops.
public struct RecentlyUsed<Key: Hashable> {
    public let limit: Int
    private var lastUse: [Key: UInt64] = [:]
    private var clock: UInt64 = 0

    public init(limit: Int) {
        self.limit = max(1, limit)
    }

    public var count: Int { lastUse.count }
    public var isEmpty: Bool { lastUse.isEmpty }

    /// Notes that `key` was used now. Answers the keys to drop, least recently used first; never `key`.
    public mutating func use(_ key: Key) -> [Key] {
        clock += 1
        lastUse[key] = clock
        var dropped: [Key] = []
        while lastUse.count > limit, let oldest = lastUse.min(by: { $0.value < $1.value })?.key {
            lastUse[oldest] = nil
            dropped.append(oldest)
        }
        return dropped
    }

    public mutating func remove(_ key: Key) {
        lastUse[key] = nil
    }

    public mutating func removeAll() {
        lastUse = [:]
    }
}
