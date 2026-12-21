import Foundation
import SQLite3

/// Reads another browser's SQLite database (history, cookies) from a copy, so the browser can
/// keep running and its file is never locked or changed.
struct SQLiteSnapshot {
    enum Failure: Error, CustomStringConvertible {
        case open(String)
        case query(String)

        var description: String {
            switch self {
            case .open(let reason): "Couldn't open the database: \(reason)"
            case .query(let reason): "Couldn't read the database: \(reason)"
            }
        }
    }

    /// One row while it's being read. Columns count from 0.
    struct Row {
        fileprivate let statement: OpaquePointer

        func string(_ column: Int32) -> String {
            guard let text = sqlite3_column_text(statement, column) else { return "" }
            return String(cString: text)
        }

        func int(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }

        func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }

        func data(_ column: Int32) -> Data {
            let count = Int(sqlite3_column_bytes(statement, column))
            guard count > 0, let bytes = sqlite3_column_blob(statement, column) else { return Data() }
            return Data(bytes: bytes, count: count)
        }
    }

    private let folder: URL
    private var db: OpaquePointer?

    /// Copies the database with its write-ahead log into a temporary folder and opens the copy.
    init(copying file: URL) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent("db.sqlite")
        // copyItem copies a symbolic link as a link: the copy would then be opened read-write at
        // the link's target. Copy what the link points to, so only the copy is ever opened.
        let file = file.resolvingSymlinksInPath()
        do {
            try FileManager.default.copyItem(at: file, to: copy)
            for suffix in ["-wal", "-journal"] {
                let side = URL(fileURLWithPath: file.path + suffix).resolvingSymlinksInPath()
                if FileManager.default.fileExists(atPath: side.path) {
                    try? FileManager.default.copyItem(at: side, to: URL(fileURLWithPath: copy.path + suffix))
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        var handle: OpaquePointer?
        guard sqlite3_open_v2(copy.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let handle else {
            let reason = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(handle)
            try? FileManager.default.removeItem(at: folder)
            throw Failure.open(reason)
        }
        db = handle
    }

    /// Runs a query and hands each row to `read`.
    func rows(_ sql: String, _ read: (Row) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw Failure.query(db.map { String(cString: sqlite3_errmsg($0)) } ?? "closed")
        }
        defer { sqlite3_finalize(statement) }
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_ROW {
                read(Row(statement: statement))
            } else if step == SQLITE_DONE {
                return
            } else {
                throw Failure.query(db.map { String(cString: sqlite3_errmsg($0)) } ?? "closed")
            }
        }
    }

    /// Closes the copy and deletes it.
    mutating func close() {
        sqlite3_close(db)
        db = nil
        try? FileManager.default.removeItem(at: folder)
    }

    /// Deletes copies left behind by an import that didn't finish (a crash, a quit).
    static func removeLeftovers() {
        let temp = FileManager.default.temporaryDirectory
        let items = (try? FileManager.default.contentsOfDirectory(at: temp, includingPropertiesForKeys: nil)) ?? []
        for item in items where item.lastPathComponent.hasPrefix("import-") {
            try? FileManager.default.removeItem(at: item)
        }
    }

    /// Opens a copy of `file`, runs `body` and always deletes the copy.
    static func reading<T>(_ file: URL, _ body: (SQLiteSnapshot) throws -> T) throws -> T {
        var snapshot = try SQLiteSnapshot(copying: file)
        defer { snapshot.close() }
        return try body(snapshot)
    }
}
