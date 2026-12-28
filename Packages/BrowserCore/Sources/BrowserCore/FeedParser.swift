import Foundation
#if canImport(FoundationXML)
// On Linux, XMLParser lives in Foundation's XML module.
import FoundationXML
#endif

/// A downloaded RSS or Atom feed, for live folders.
public struct ParsedFeed: Equatable, Sendable {
    public var title: String
    public var items: [LiveItem]
}

/// Reads RSS 2.0, RSS 1.0 (RDF) and Atom with Foundation's XMLParser. Entries without a web
/// address are skipped: a folder only lists what it can open.
public enum FeedParser {
    public enum Failure: Error, Equatable {
        /// Not XML, or XML that isn't a feed.
        case notAFeed
    }

    /// The most entries read from one feed.
    static let maxEntries = 200

    /// `<!ENTITY` in UTF-8 and UTF-16. No feed needs to declare entities; a hostile one declares
    /// them nested, to grow a few hundred bytes into gigabytes when they're expanded (NAV4-2).
    private static let entityDeclarations: [Data] = [
        Data("<!ENTITY".utf8),
        Data("<!ENTITY".utf16.flatMap { [UInt8($0 & 0xff), UInt8($0 >> 8)] }),
        Data("<!ENTITY".utf16.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xff)] }),
    ]

    public static func parse(_ data: Data, baseURL: URL? = nil) throws -> ParsedFeed {
        guard !entityDeclarations.contains(where: { data.range(of: $0) != nil }) else { throw Failure.notAFeed }
        let reader = FeedReader(baseURL: baseURL)
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        let finished = parser.parse()
        // A feed cut short still gives the entries read before the error.
        guard reader.isFeed, finished || !reader.items.isEmpty else { throw Failure.notAFeed }
        return ParsedFeed(title: reader.feedTitle.trimmingCharacters(in: .whitespacesAndNewlines), items: reader.items)
    }
}

private final class FeedReader: NSObject, XMLParserDelegate {
    let baseURL: URL?
    private(set) var isFeed = false
    private(set) var feedTitle = ""
    private(set) var items: [LiveItem] = []

    /// Element names from the root, without namespace prefixes.
    private var path: [String] = []
    private var text = ""
    private var entry: Entry?

    private struct Entry {
        var title = ""
        var link: URL?
        /// RSS `guid` or Atom `id`, used when there's no link and it's a web address.
        var identifier: String?
    }

    init(baseURL: URL?) {
        self.baseURL = baseURL
    }

    private static func localName(_ name: String) -> String {
        String(name.split(separator: ":").last ?? Substring(name)).lowercased()
    }

    private var parent: String? { path.dropLast().last }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = Self.localName(elementName)
        if path.isEmpty { isFeed = ["rss", "feed", "rdf"].contains(name) }
        path.append(name)
        text = ""
        if name == "item" || name == "entry" {
            entry = Entry()
        } else if name == "link", entry != nil, parent == "item" || parent == "entry", let href = attributeDict["href"] {
            // Atom: <link rel="alternate" href="..."/>; no rel means alternate.
            let rel = attributeDict["rel"] ?? "alternate"
            if rel == "alternate", entry?.link == nil { entry?.link = LiveItem.webURL(href, relativeTo: baseURL) }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(decoding: CDATABlock, as: UTF8.self)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = Self.localName(elementName)
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if var current = entry {
            if name == "item" || name == "entry" {
                finish(current)
                entry = nil
            } else if parent == "item" || parent == "entry" {
                switch name {
                case "title": current.title = value
                case "link" where current.link == nil: current.link = LiveItem.webURL(value, relativeTo: baseURL)
                case "guid", "id": current.identifier = value
                default: break
                }
                entry = current
            }
        } else if name == "title", feedTitle.isEmpty, parent == "channel" || parent == "feed" {
            feedTitle = value
        }
        if !path.isEmpty { path.removeLast() }
        text = ""
        if items.count >= FeedParser.maxEntries { parser.abortParsing() }
    }

    private func finish(_ entry: Entry) {
        guard let url = entry.link ?? LiveItem.webURL(entry.identifier) else { return }
        items.append(LiveItem(url: url, title: entry.title))
    }
}
