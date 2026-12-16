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
        self.source = source
        self.line = line
        self.time = time
    }
}

/// The latest console lines of one tab, kept in memory only, for `page.console`.
public struct ConsoleLog: Equatable, Sendable {
    public static let capacity = 300
    public static let maxMessageLength = 2_000

    public private(set) var entries: [ConsoleEntry] = []
    /// Lines dropped because the log was full.
    public private(set) var dropped = 0

    public init() {}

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
