import Foundation

/// Raw files shown formatted: a tab that loads a bare Markdown, JSON, CSV/TSV or source file
/// (the browser's plain text view, one `<pre>`) gets it rendered, with a Raw switch. The Viewer
/// feature's page script decides with the rules here, which it gets as JSON (`rulesJSON`), so the
/// rules run in tests too. Everything else, every HTML page included, is left alone.
public enum TextViewer {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case markdown, json, csv, tsv, code
    }

    /// What a file is shown as: its kind and, for code, the language its colors follow.
    public struct Format: Equatable, Codable, Sendable {
        public var kind: Kind
        public var language: String?

        public init(_ kind: Kind, language: String? = nil) {
            self.kind = kind
            self.language = language
        }
    }

    /// Files larger than this stay raw: formatting them would make the tab slow.
    public static let maxCharacters = 5_000_000

    /// MIME types that say what a file is, whatever its name.
    public static let mimeTypes: [String: Kind] = [
        "text/markdown": .markdown, "text/x-markdown": .markdown,
        "application/json": .json, "text/json": .json, "application/ld+json": .json,
        "application/manifest+json": .json, "application/geo+json": .json,
        "text/csv": .csv, "text/tab-separated-values": .tsv,
    ]

    /// File extensions, for files served as plain text or opened from disk.
    public static let extensions: [String: Format] = {
        var table: [String: Format] = [
            "md": .init(.markdown), "markdown": .init(.markdown), "mdown": .init(.markdown),
            "json": .init(.json), "geojson": .init(.json), "webmanifest": .init(.json),
            "csv": .init(.csv), "tsv": .init(.tsv),
        ]
        for (language, names) in languages {
            for name in names { table[name] = .init(.code, language: language) }
        }
        return table
    }()

    /// The languages code is colored for, by the extensions they use. The page script knows each
    /// language's keywords and comment marks.
    public static let languages: [String: [String]] = [
        "c": ["c", "h", "cc", "cpp", "cxx", "hpp", "hh", "m", "mm"],
        "csharp": ["cs"],
        "css": ["css", "scss", "less"],
        "go": ["go"],
        "java": ["java", "kt", "kts", "scala"],
        "javascript": ["js", "mjs", "cjs", "jsx", "ts", "tsx"],
        "php": ["php"],
        "python": ["py", "pyw"],
        "ruby": ["rb"],
        "rust": ["rs"],
        "shell": ["sh", "bash", "zsh", "fish"],
        "sql": ["sql"],
        "swift": ["swift"],
        "yaml": ["yml", "yaml", "toml", "ini", "conf"],
    ]

    /// How a document is shown, from its MIME type and its URL; nil leaves it as it is. A MIME type
    /// that names a kind wins; otherwise the file's extension decides, for any type but HTML
    /// (servers often send source files as `text/plain` or `application/octet-stream`, and files
    /// from disk get a type guessed from their name). The page script also checks that the page is
    /// the browser's own plain text view, so a real page is never touched.
    public static func format(contentType: String, url: URL?) -> Format? {
        let type = contentType.split(separator: ";").first.map {
            $0.trimmingCharacters(in: .whitespaces).lowercased()
        } ?? ""
        if type == "text/html" || type == "application/xhtml+xml" { return nil }
        if let kind = mimeTypes[type] { return Format(kind) }
        if type.hasSuffix("+json") { return Format(.json) }
        guard let name = url?.lastPathComponent, let dot = name.lastIndex(of: ".") else { return nil }
        let fileExtension = name[name.index(after: dot)...].lowercased()
        return extensions[fileExtension]
    }

    /// The rules for the page script, as one JSON object:
    /// `{"mime": {type: kind}, "ext": {extension: [kind, language]}, "max": characters}`.
    public static var rulesJSON: String {
        struct Rules: Encodable {
            var mime: [String: String]
            var ext: [String: [String]]
            var max: Int
        }
        let rules = Rules(
            mime: mimeTypes.mapValues(\.rawValue),
            ext: extensions.mapValues { format in [format.kind.rawValue] + (format.language.map { [$0] } ?? []) },
            max: maxCharacters
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(rules)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// What the page script answers to `viewer.toggleRaw`.
    public enum Answer: Equatable, Sendable {
        case raw, formatted

        /// Nil (the page went away, or it's not a file Koru formats) or anything unexpected
        /// throws, with a message for the person.
        public init(_ raw: String?) throws {
            switch raw {
            case "raw": self = .raw
            case "formatted": self = .formatted
            default: throw CommandError.unavailable("This tab isn't a Markdown, JSON, CSV or code file.")
            }
        }
    }
}
