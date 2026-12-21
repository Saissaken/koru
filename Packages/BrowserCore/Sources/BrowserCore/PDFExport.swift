import Foundation

/// Where `page.savePDF` writes its file.
///
/// People choose the place in a save panel, or give any path. Agents may only write inside the
/// Downloads folder: a path from an agent could otherwise overwrite any file the app can reach.
/// Downloads is where saved files are expected, and the app already has access to it.
public enum PDFExport {
    /// A file name for a page: its title without characters that make bad file names, ending in `.pdf`.
    public static func fileName(forTitle title: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines)
        let cleaned = title.unicodeScalars.map { unsafe.contains($0) ? " " : String($0) }.joined()
        let words = cleaned.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var name = String(words.prefix(120)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if name.isEmpty { name = "Page" }
        return name + ".pdf"
    }

    /// The file to write.
    /// - Parameters:
    ///   - path: The path asked for. Empty or nil: a file named after the page in `downloads`.
    ///     A relative path is relative to `downloads`; `~` is the home folder. `.pdf` is added if missing.
    ///   - title: The page's title, for the default name.
    ///   - downloads: The Downloads folder.
    ///   - onlyInDownloads: True for agents: anything outside `downloads` is refused, and no file is replaced.
    ///   - exists: Whether a file is already there. A default name never replaces a file; it gets a number.
    public static func destination(
        path: String?,
        title: String,
        downloads: URL,
        onlyInDownloads: Bool,
        exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) throws -> URL {
        let folder = downloads.standardizedFileURL
        let requested = path?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !requested.isEmpty else {
            return available(folder.appendingPathComponent(fileName(forTitle: title)), exists: exists)
        }
        // NUL cuts a path short when it reaches the file system: "a.command\0" would be written
        // as "a.command", past the .pdf check. No control character belongs in a file name.
        guard !requested.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw CommandError.invalidValue("file name", requested.debugDescription)
        }
        let expanded = (requested as NSString).expandingTildeInPath
        var url = expanded.hasPrefix("/")
            ? URL(fileURLWithPath: expanded)
            : folder.appendingPathComponent(expanded)
        url = url.standardizedFileURL
        if url.pathExtension.lowercased() != "pdf" { url = url.appendingPathExtension("pdf") }
        guard !url.lastPathComponent.hasPrefix(".") else { throw CommandError.invalidValue("file name", requested) }
        if onlyInDownloads, !isInside(url, folder) {
            throw CommandError.unavailable("Agents can only save PDFs in the Downloads folder (\(folder.path)). Give a file name, or a path inside it.")
        }
        // An agent never replaces a file that is already there, like a statement the user saved:
        // its PDF gets a free name next to it.
        guard onlyInDownloads else { return url }
        let free = available(url, exists: exists)
        guard !exists(free) else { throw CommandError.unavailable("\(url.lastPathComponent) and the names after it are taken. Give another name.") }
        return free
    }

    /// Whether `url` lies below `folder`, comparing whole path components.
    public static func isInside(_ url: URL, _ folder: URL) -> Bool {
        let parent = folder.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let child = url.standardizedFileURL.deletingLastPathComponent().resolvingSymlinksInPath().pathComponents
        return child.count >= parent.count && Array(child.prefix(parent.count)) == parent
    }

    /// `name.pdf`, or `name 2.pdf`, `name 3.pdf`… if that one is taken.
    private static func available(_ url: URL, exists: (URL) -> Bool) -> URL {
        guard exists(url) else { return url }
        let base = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        for number in 2...999 {
            let candidate = folder.appendingPathComponent("\(base) \(number).pdf")
            if !exists(candidate) { return candidate }
        }
        return url
    }

    /// Whether data looks like a PDF file.
    public static func isPDF(_ data: Data) -> Bool {
        data.starts(with: Array("%PDF".utf8))
    }
}
