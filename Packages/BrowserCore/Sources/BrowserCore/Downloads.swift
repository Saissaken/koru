import Foundation

// Downloads: the list, file names and what the panel shows. Pure, so it's tested on Linux.
// The WebKit side (WKDownload) lives in WebEngine and only reports progress here.

/// One file being downloaded, or downloaded before.
public struct Download: Identifiable, Hashable, Codable, Sendable {
    public enum State: String, Hashable, Codable, Sendable {
        case downloading, finished, failed, cancelled
    }

    public var id: UUID
    public var fileName: String
    /// Where it came from, when known.
    public var sourceURL: URL?
    /// Where it's saved. Set once the destination is chosen.
    public var fileURL: URL?
    public var state: State
    public var receivedBytes: Int64
    /// Nil while the server hasn't said how big the file is.
    public var totalBytes: Int64?
    public var startedAt: Date
    public var finishedAt: Date?
    /// Why it failed, in a few words.
    public var error: String?
    /// The profile it was downloaded in, so Retry uses the same sign-ins. Nil for downloads from before.
    public var profileID: UUID?

    public init(id: UUID = UUID(), fileName: String, sourceURL: URL? = nil, fileURL: URL? = nil, state: State = .downloading,
                receivedBytes: Int64 = 0, totalBytes: Int64? = nil, startedAt: Date = Date(), profileID: UUID? = nil) {
        self.id = id
        self.profileID = profileID
        self.fileName = fileName
        self.sourceURL = sourceURL
        self.fileURL = fileURL
        self.state = state
        self.receivedBytes = receivedBytes
        self.totalBytes = totalBytes
        self.startedAt = startedAt
    }

    public var isActive: Bool { state == .downloading }

    /// A failed or cancelled download can start again: from where it stopped when WebKit kept resume data,
    /// otherwise from its address.
    public var canResume: Bool { state == .failed || state == .cancelled }

    /// From 0 to 1, or nil when the size isn't known.
    public var fraction: Double? {
        guard let totalBytes, totalBytes > 0 else { return state == .finished ? 1 : nil }
        return min(1, max(0, Double(receivedBytes) / Double(totalBytes)))
    }

    /// "45%", "3.2 MB" or "Done", for the command bar and the panel.
    public var statusText: String {
        switch state {
        case .downloading:
            if let fraction { return "\(Int((fraction * 100).rounded(.down)))%" }
            return Download.byteCount(receivedBytes)
        case .finished: return Download.byteCount(totalBytes ?? receivedBytes)
        case .failed: return error ?? "Failed"
        case .cancelled: return "Cancelled"
        }
    }

    /// File sizes like Finder shows them: decimal units.
    public static func byteCount(_ bytes: Int64) -> String {
        let units = ["bytes", "KB", "MB", "GB", "TB"]
        var value = Double(max(0, bytes))
        var unit = 0
        while value >= 1000, unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        if unit == 0 { return "\(Int(value)) \(units[0])" }
        let rounded = value < 10 ? (value * 10).rounded() / 10 : value.rounded()
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        return "\(text) \(units[unit])"
    }
}

/// Every download, newest first. Kept between launches so the panel can still open old files.
public struct DownloadList: Hashable, Codable, Sendable {
    public static let maxItems = 50

    public private(set) var items: [Download] = []

    public init(items: [Download] = []) {
        self.items = Array(items.prefix(Self.maxItems))
    }

    public func item(_ id: Download.ID) -> Download? { items.first { $0.id == id } }
    public var active: [Download] { items.filter(\.isActive) }

    public mutating func add(_ download: Download) {
        items.removeAll { $0.id == download.id }
        items.insert(download, at: 0)
        if items.count > Self.maxItems {
            // Drop the oldest that aren't running.
            if let last = items.lastIndex(where: { !$0.isActive }) { items.remove(at: last) }
        }
    }

    public mutating func update(_ id: Download.ID, _ change: (inout Download) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
    }

    public mutating func progress(_ id: Download.ID, received: Int64, total: Int64?) {
        update(id) { item in
            guard item.isActive else { return }
            item.receivedBytes = received
            if let total, total > 0 { item.totalBytes = total }
        }
    }

    public mutating func finish(_ id: Download.ID, at date: Date = Date()) {
        update(id) { item in
            item.state = .finished
            item.finishedAt = date
            if let total = item.totalBytes { item.receivedBytes = max(item.receivedBytes, total) }
            else { item.totalBytes = item.receivedBytes }
        }
    }

    public mutating func fail(_ id: Download.ID, reason: String, at date: Date = Date()) {
        update(id) { item in
            guard item.isActive else { return }
            item.state = .failed
            item.error = reason
            item.finishedAt = date
        }
    }

    public mutating func cancel(_ id: Download.ID, at date: Date = Date()) {
        update(id) { item in
            guard item.isActive else { return }
            item.state = .cancelled
            item.finishedAt = date
        }
    }

    /// Starts a failed or cancelled download again. `keepingBytes` when WebKit resumes where it stopped;
    /// otherwise it starts over and gets its file name again.
    public mutating func restart(_ id: Download.ID, keepingBytes: Bool) {
        update(id) { item in
            guard item.canResume else { return }
            item.state = .downloading
            item.error = nil
            item.finishedAt = nil
            if !keepingBytes {
                item.receivedBytes = 0
                item.totalBytes = nil
            }
        }
    }

    /// Removes the downloads that ended from the list. Files stay where they are.
    /// Returns what it removed, so `restore(_:)` can put it back for Undo.
    @discardableResult
    public mutating func clearEnded() -> ClearedDownloads {
        let removed = items.enumerated().filter { !$0.element.isActive }.map { ClearedDownloads.Entry(index: $0.offset, item: $0.element) }
        items.removeAll { !$0.isActive }
        return ClearedDownloads(entries: removed, keptCount: items.count)
    }

    /// Puts cleared downloads back where they were. Downloads that started since stay first, as they are newer.
    /// Entries already in the list are skipped, so undoing twice changes nothing.
    public mutating func restore(_ cleared: ClearedDownloads) {
        let listed = Set(items.map(\.id))
        let added = max(items.count - cleared.keptCount, 0)
        for entry in cleared.entries.sorted(by: { $0.index < $1.index }) where !listed.contains(entry.item.id) {
            items.insert(entry.item, at: min(entry.index + added, items.count))
        }
    }

    /// After a relaunch nothing is still running: what was in progress was interrupted.
    public func afterRelaunch() -> DownloadList {
        var copy = self
        for item in items where item.isActive { copy.fail(item.id, reason: "Interrupted") }
        return copy
    }
}

/// Where downloads are saved when it isn't the Downloads folder (Settings › General, `settings.downloadFolder`).
public struct DownloadLocation: Codable, Sendable, Equatable {
    /// The folder's absolute path.
    public var path: String
    /// A security-scoped bookmark, made when the folder is chosen in a panel, so the sandboxed app keeps
    /// access to it across launches. Nil for a path given by command: that works only where Koru may write anyway.
    public var bookmark: Data?

    public init(path: String, bookmark: Data? = nil) {
        self.path = path
        self.bookmark = bookmark
    }

    /// The folder's name, for Settings.
    public var name: String { (path as NSString).lastPathComponent }

    /// An absolute, clean folder path from what was typed: `~` is the home folder, `file://` addresses work,
    /// `.` and `..` are resolved. Nil for an empty or relative path.
    public static func folderPath(from raw: String, home: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("file:") {
            guard let url = URL(string: text), url.isFileURL else { return nil }
            text = url.path
        }
        if text == "~" {
            text = home
        } else if text.hasPrefix("~/") {
            text = (home as NSString).appendingPathComponent(String(text.dropFirst(2)))
        }
        guard text.hasPrefix("/") else { return nil }
        var clean = URL(fileURLWithPath: text).standardized.path
        while clean.count > 1, clean.hasSuffix("/") { clean.removeLast() }
        return clean.isEmpty ? nil : clean
    }
}

/// Downloads that `DownloadList.clearEnded()` removed, with their places, for Undo.
public struct ClearedDownloads: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public var index: Int
        public var item: Download
    }

    public var entries: [Entry]
    /// How many downloads were still in the list after clearing: new ones push the old places down.
    public var keptCount: Int

    public init(entries: [Entry], keptCount: Int = 0) {
        self.entries = entries
        self.keptCount = keptCount
    }

    public var isEmpty: Bool { entries.isEmpty }
}

/// Safe, unique file names in the Downloads folder.
public enum DownloadNaming {
    /// A name that can't escape the folder or hide itself: no slashes, colons, control characters or leading dots.
    /// Runs of spaces become one, so "invoice.pdf" followed by fifty spaces and ".command" can't
    /// push the real extension out of sight, and a document-looking extension in front of one that
    /// runs code is defused: "invoice.pdf.command" becomes "invoice_pdf.command", because Finder
    /// hides the last extension by default and would show "invoice.pdf".
    public static func sanitized(_ suggested: String) -> String {
        var name = suggested.components(separatedBy: CharacterSet(charactersIn: "/\\:").union(.controlCharacters).union(invisible)).joined(separator: "-")
        name = tidied(name)
        if name.count > 200 || name.utf8.count > maxNameBytes {
            // A long "extension" is only the end of a long name: it's cut like the rest.
            let ext = (name as NSString).pathExtension
            let suffix = !ext.isEmpty && ext.utf8.count <= 32 ? "." + ext : ""
            var base = String((suffix.isEmpty ? name : (name as NSString).deletingPathExtension).prefix(200 - suffix.count))
            while !base.isEmpty, base.utf8.count + suffix.utf8.count > maxNameBytes { base.removeLast() }
            // The cut can end on a dot or a space: tidy again so a second pass changes nothing.
            name = tidied(base + suffix)
        }
        return name.isEmpty ? "Download" : name
    }

    /// The longest file name macOS takes, in UTF-8 bytes.
    static let maxNameBytes = 255

    /// One space for each run of blanks, no dots or spaces at either end, and no disguised double extension.
    /// Never makes a name longer.
    private static func tidied(_ text: String) -> String {
        var name = text.components(separatedBy: blank).filter { !$0.isEmpty }.joined(separator: " ")
        name = withoutLeadingDots(name)
        while name.hasSuffix(".") || name.hasSuffix(" ") { name.removeLast() }
        return defusingDoubleExtension(name.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Without spaces around it and without leading dots, even when spaces and dots alternate (". .profile").
    private static func withoutLeadingDots(_ text: String) -> String {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = name.first, first == "." || first.isWhitespace { name.removeFirst() }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Direction marks and other invisible format characters (Unicode category Cf), listed too
    /// because they are what "gpj.exe" tricks are made of: U+202E shows "photo\u{202E}gpj.app" as "photoppa.jpg".
    private static let invisible = CharacterSet(charactersIn: "\u{200B}\u{200C}\u{200D}\u{200E}\u{200F}\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}\u{2060}\u{2066}\u{2067}\u{2068}\u{2069}\u{FEFF}")
    /// Spaces, and characters that draw as blank space without counting as it.
    private static let blank = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{115F}\u{1160}\u{2800}\u{3164}\u{FFA0}"))

    /// Extensions macOS opens by running something, installing something, or following a link
    /// to another file or app. Quarantine still applies to them; this only decides how names read.
    public static let riskyExtensions: Set<String> = [
        "app", "command", "tool", "terminal", "sh", "bash", "zsh", "csh", "ksh", "py", "pl", "rb",
        "scpt", "scptd", "applescript", "workflow", "action", "pkg", "mpkg", "dmg", "jar",
        "webloc", "inetloc", "fileloc", "url", "mobileconfig", "prefpane", "kext", "osax", "saver",
        "plugin", "bundle", "dylib", "service", "xpc", "qlgenerator", "shortcut",
    ]

    /// Extensions of files people open without a second thought, used to dress up a risky one.
    static let disguises: Set<String> = [
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "rtf", "csv", "pages", "numbers", "key",
        "jpg", "jpeg", "png", "gif", "heic", "webp", "mp3", "mp4", "mov", "zip", "html", "htm",
    ]

    /// Whether opening the file can run code or follow a link elsewhere.
    public static func isRisky(_ name: String) -> Bool {
        riskyExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// "invoice.pdf.command" → "invoice_pdf.command": the dot before a risky extension's
    /// disguise goes, so Finder can't show the file as "invoice.pdf".
    static func defusingDoubleExtension(_ name: String) -> String {
        guard isRisky(name) else { return name }
        let ext = (name as NSString).pathExtension
        // "invoice.pdf .command" reads as "invoice.pdf " in Finder, so a space before the dot counts too.
        let base = (name as NSString).deletingPathExtension.trimmingCharacters(in: .whitespaces)
        let inner = (base as NSString).pathExtension
        guard disguises.contains(inner.lowercased()), !(base as NSString).deletingPathExtension.isEmpty else { return name }
        return (base as NSString).deletingPathExtension + "_" + inner + "." + ext
    }

    /// "report.pdf", then "report 2.pdf", "report 3.pdf", like Finder. `taken` says whether a name is used.
    public static func unique(_ name: String, taken: (String) -> Bool) -> String {
        guard taken(name) else { return name }
        let ns = name as NSString
        // Keep double extensions like .tar.gz together.
        var ext = ns.pathExtension
        var base = ns.deletingPathExtension
        let inner = (base as NSString).pathExtension
        if inner == "tar" {
            ext = "tar." + ext
            base = (base as NSString).deletingPathExtension
        }
        var number = 2
        while true {
            let candidate = ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)"
            if !taken(candidate) { return candidate }
            number += 1
        }
    }
}
