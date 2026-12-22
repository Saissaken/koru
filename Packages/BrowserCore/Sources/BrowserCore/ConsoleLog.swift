import Foundation

/// One line a page wrote to its JavaScript console, or an error it didn't catch.
public struct ConsoleEntry: Codable, Equatable, Sendable {
    public enum Level: String, Codable, Sendable, CaseIterable {
        case log, info, warn, error, debug
    }

    public var level: Level
    public var message: String
    /// The script and line, for uncaught errors.
    public var source: String?
    public var line: Int?
    public var time: Date

    public init(level: Level, message: String, source: String? = nil, line: Int? = nil, time: Date = Date()) {
        self.level = level
        self.message = String(message.prefix(ConsoleLog.maxMessageLength))
        // A page can post to the console bridge itself, with any body: keep only what fits.
        self.source = source.map { String($0.prefix(ConsoleLog.maxSourceLength)) }
        self.line = line
        self.time = time
    }
}

/// The latest console lines of one tab, kept in memory only, for `page.console`.
public struct ConsoleLog: Equatable, Sendable {
    public static let capacity = 300
    public static let maxMessageLength = 2_000
    public static let maxSourceLength = 500
    /// Lines a page may add each second. Koru's page script sends no more, but a page can post to
    /// the bridge directly; past this, lines are counted as dropped.
    public static let maxPerSecond = 100

    public private(set) var entries: [ConsoleEntry] = []
    /// Lines dropped because the log was full or the page sent too many at once.
    public private(set) var dropped = 0

    private var windowStart = Date.distantPast
    private var inWindow = 0

    public init() {}

    /// Adds a line a page sent, at most `maxPerSecond` a second by the entries' times.
    public mutating func record(_ entry: ConsoleEntry) {
        if entry.time.timeIntervalSince(windowStart) >= 1 || entry.time < windowStart {
            windowStart = entry.time
            inWindow = 0
        }
        inWindow += 1
        guard inWindow <= Self.maxPerSecond else {
            dropped += 1
            return
        }
        append(entry)
    }

    public mutating func append(_ entry: ConsoleEntry) {
        entries.append(entry)
        if entries.count > Self.capacity {
            entries.removeFirst(entries.count - Self.capacity)
            dropped += 1
        }
    }

    public mutating func clear() {
        entries = []
        dropped = 0
    }

    /// The newest `limit` lines, oldest first, optionally only `level` and worse
    /// (error ⊂ warn ⊂ everything).
    public func recent(_ limit: Int, minimum level: ConsoleEntry.Level? = nil) -> [ConsoleEntry] {
        let filtered = level.map { minimum in entries.filter { Self.rank($0.level) >= Self.rank(minimum) } } ?? entries
        return Array(filtered.suffix(max(0, limit)))
    }

    static func rank(_ level: ConsoleEntry.Level) -> Int {
        switch level {
        case .debug: 0
        case .log, .info: 1
        case .warn: 2
        case .error: 3
        }
    }
}
