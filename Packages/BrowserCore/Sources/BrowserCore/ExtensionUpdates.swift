import Foundation
#if canImport(FoundationXML)
// On Linux, XMLParser lives in Foundation's XML module.
import FoundationXML
#endif

// Updates for extensions installed from the Chrome Web Store: asked of the same update service
// Chrome asks, once a day and on `extensions.checkUpdates`.

/// An extension's version as Chrome reads it: one to four whole numbers from 0 to 65535,
/// separated by dots. Missing parts count as 0, so 1.2 and 1.2.0 are the same version.
public struct ExtensionVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let parts: [Int]

    public init?(_ text: String) {
        let pieces = text.trimmingCharacters(in: .whitespaces).split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(pieces.count) else { return nil }
        var parts: [Int] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.count <= 5, piece.allSatisfy({ $0 >= "0" && $0 <= "9" }),
                  let number = Int(piece), number <= 65_535 else { return nil }
            parts.append(number)
        }
        self.parts = parts
    }

    private var padded: [Int] { parts + Array(repeating: 0, count: 4 - parts.count) }

    public static func < (lhs: ExtensionVersion, rhs: ExtensionVersion) -> Bool {
        lhs.padded.lexicographicallyPrecedes(rhs.padded)
    }

    public static func == (lhs: ExtensionVersion, rhs: ExtensionVersion) -> Bool { lhs.padded == rhs.padded }

    public func hash(into hasher: inout Hasher) { hasher.combine(padded) }

    public var description: String { parts.map(String.init).joined(separator: ".") }
}

extension ChromeWebStore {
    /// How often Koru asks the store for newer versions, as Chrome does.
    public static let updateInterval: TimeInterval = 24 * 60 * 60

    /// The Chrome version Koru gives the store: the one its Chrome user agent claims, as Chrome
    /// does. The store refuses versions it thinks too old.
    public static func chromeVersion(on date: Date = Date()) -> String {
        "\(UserAgent.chromeMajor(on: date)).0.0.0"
    }

    /// The update check for these extensions (id and installed version), in one request as Chrome
    /// sends it. Nil when none has a valid id and version.
    public static func updateCheckURL(for extensions: [(id: String, version: String)], chromeVersion: String) -> URL? {
        let items = extensions.compactMap { item -> String? in
            guard ExtensionID.isValid(item.id), let version = ExtensionVersion(item.version) else { return nil }
            // Ids are a–p and versions digits and dots, so only the separators need escaping.
            return "x=id%3D\(item.id)%26v%3D\(version)%26uc"
        }
        guard !items.isEmpty, ExtensionVersion(chromeVersion) != nil else { return nil }
        var components = URLComponents(string: "https://clients2.google.com/service/update2/crx")!
        components.percentEncodedQuery = (["response=updatecheck", "acceptformat=crx3", "prodversion=\(chromeVersion)"] + items)
            .joined(separator: "&")
        return components.url
    }

    /// The versions the update service offers, by extension id, from its XML answer. Extensions
    /// with no update (`noupdate`) or an error are left out.
    public static func offeredVersions(in data: Data) -> [String: ExtensionVersion] {
        let reader = UpdateCheckReader()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        _ = parser.parse()
        return reader.offered
    }

    /// The ids among `installed` that the store has a newer version of.
    public static func updates(for installed: [InstalledExtension], offered: [String: ExtensionVersion]) -> [String] {
        installed.compactMap { item in
            guard let newer = offered[item.id], let current = ExtensionVersion(item.version), current < newer else { return nil }
            return item.id
        }
    }
}

extension InstalledExtension {
    /// Installed from the Chrome Web Store, so the store keeps it up to date.
    public var isFromWebStore: Bool {
        if case .webStore = source { return true }
        return false
    }

    /// Whether this version is older than `previous`, or isn't a version at all: an update never
    /// installs one, whatever the store answered (EXT2-4).
    public func isOlder(than previous: InstalledExtension) -> Bool {
        guard let theirs = ExtensionVersion(previous.version) else { return false }
        guard let mine = ExtensionVersion(version) else { return true }
        return mine < theirs
    }

    /// Whether this version asks for permissions or sites `previous` didn't: an update that
    /// does waits for you to agree, as in Chrome.
    public func asksForMore(than previous: InstalledExtension) -> Bool {
        !Set(permissions).isSubset(of: previous.permissions) || !Set(hosts).isSubset(of: previous.hosts)
    }
}

/// Reads `<app appid="…"><updatecheck status="ok" version="…"/></app>` from the update service.
private final class UpdateCheckReader: NSObject, XMLParserDelegate {
    private(set) var offered: [String: ExtensionVersion] = [:]
    private var app: String?

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName.split(separator: ":").last.map(String.init) {
        case "app":
            app = attributeDict["appid"].flatMap { ExtensionID.isValid($0) ? $0 : nil }
        case "updatecheck":
            guard let app, attributeDict["status"] == "ok", let version = attributeDict["version"].flatMap(ExtensionVersion.init) else { return }
            offered[app] = version
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName.split(separator: ":").last == "app" { app = nil }
    }
}
