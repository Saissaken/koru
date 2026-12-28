import Foundation

// Chrome extensions: what Koru reads from a manifest, the list of installed extensions,
// and where an install comes from. WebKit runs them (WKWebExtensionController); this is the
// part that needs no Mac, so it's tested on Linux.

/// What Koru reads from an extension's manifest.json. Unknown keys are ignored.
public struct ExtensionManifest: Sendable, Equatable {
    public var name: String
    public var version: String
    public var summary: String
    public var manifestVersion: Int
    /// API permissions, like "storage" or "tabs".
    public var permissions: [String]
    /// Sites it may read and change, like "https://*.example.com/*" or "<all_urls>". Includes content script matches.
    public var hosts: [String]
    /// API permissions it may ask for later (`optional_permissions`). It gets each only when you allow it.
    public var optionalPermissions: [String]
    /// Sites it may ask for later (`optional_host_permissions`, and sites in version 2's `optional_permissions`).
    public var optionalHosts: [String]
    /// The base64 public key some manifests carry. It fixes the extension's id.
    public var key: String?
    /// The page shown from the toolbar button, if any.
    public var popup: String?
    /// The extension's settings page, if any.
    public var optionsPage: String?

    public enum ReadError: Error, Equatable, CustomStringConvertible {
        case notJSON
        case missing(String)
        case unsupportedVersion(Int)

        public var description: String {
            switch self {
            case .notJSON: "Its manifest.json isn't valid JSON."
            case .missing(let key): "Its manifest.json has no \"\(key)\"."
            case .unsupportedVersion(let version): "Manifest version \(version) isn't supported. Koru runs versions 2 and 3."
            }
        }
    }

    /// - Parameter messages: the default locale's messages (see `messages(from:)`), for names like `__MSG_appName__`.
    public init(json data: Data, messages: [String: String] = [:]) throws {
        guard let object = try? JSONSerialization.jsonObject(with: Self.withoutComments(data)), let json = object as? [String: Any] else {
            throw ReadError.notJSON
        }
        guard let rawName = json["name"] as? String, !rawName.isEmpty else { throw ReadError.missing("name") }
        guard let version = json["version"] as? String else { throw ReadError.missing("version") }
        let manifestVersion = (json["manifest_version"] as? Int) ?? 0
        guard manifestVersion == 2 || manifestVersion == 3 else { throw ReadError.unsupportedVersion(manifestVersion) }

        name = Self.localized(rawName, messages: messages)
        self.version = version
        summary = Self.localized(json["description"] as? String ?? "", messages: messages)
        self.manifestVersion = manifestVersion
        key = json["key"] as? String

        // Version 2 lists sites among its permissions; version 3 keeps them apart.
        let listed = json["permissions"] as? [String] ?? []
        var hosts = json["host_permissions"] as? [String] ?? []
        permissions = listed.filter { !Self.isHostPattern($0) }
        hosts += listed.filter(Self.isHostPattern)
        for script in json["content_scripts"] as? [[String: Any]] ?? [] {
            hosts += script["matches"] as? [String] ?? []
        }
        var unique: [String] = []
        for host in hosts where !unique.contains(host) { unique.append(host) }
        self.hosts = unique
        let optional = json["optional_permissions"] as? [String] ?? []
        optionalPermissions = optional.filter { !Self.isHostPattern($0) }
        optionalHosts = (json["optional_host_permissions"] as? [String] ?? []) + optional.filter(Self.isHostPattern)

        let action = (json["action"] ?? json["browser_action"] ?? json["page_action"]) as? [String: Any]
        popup = (action?["default_popup"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let options = (json["options_ui"] as? [String: Any])?["page"] as? String
        optionsPage = options ?? json["options_page"] as? String
    }

    /// Whether a permission entry is a site pattern rather than an API.
    static func isHostPattern(_ entry: String) -> Bool {
        entry == "<all_urls>" || entry.contains("://")
    }

    /// Whether it may read and change every site.
    public var readsEverySite: Bool {
        hosts.contains { $0 == "<all_urls>" || $0.hasPrefix("*://*/") || $0.hasPrefix("http://*/") || $0.hasPrefix("https://*/") }
    }

    /// A localized string from messages.json: `__MSG_name__` becomes the message, looked up ignoring case.
    static func localized(_ text: String, messages: [String: String]) -> String {
        guard text.hasPrefix("__MSG_"), text.hasSuffix("__"), text.count > 8 else { return text }
        let key = String(text.dropFirst(6).dropLast(2)).lowercased()
        return messages[key] ?? text
    }

    /// The messages of a `_locales/<locale>/messages.json` file, keyed by lowercased name.
    public static func messages(from data: Data) -> [String: String] {
        guard let json = (try? JSONSerialization.jsonObject(with: withoutComments(data))) as? [String: Any] else { return [:] }
        var messages: [String: String] = [:]
        for (key, value) in json {
            if let message = (value as? [String: Any])?["message"] as? String { messages[key.lowercased()] = message }
        }
        return messages
    }

    /// The manifest's default locale, read without the rest, to find its messages first.
    public static func defaultLocale(in data: Data) -> String? {
        ((try? JSONSerialization.jsonObject(with: withoutComments(data))) as? [String: Any])?["default_locale"] as? String
    }

    /// Chrome accepts // comments in manifest.json; JSONSerialization doesn't. Strips them outside strings.
    static func withoutComments(_ data: Data) -> Data {
        var bytes = [UInt8](data)
        // A UTF-8 byte order mark.
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        guard bytes.contains(UInt8(ascii: "/")) else { return Data(bytes) }
        var output: [UInt8] = []
        output.reserveCapacity(bytes.count)
        var index = 0
        var inString = false
        while index < bytes.count {
            let byte = bytes[index]
            if inString {
                output.append(byte)
                if byte == UInt8(ascii: "\\"), index + 1 < bytes.count {
                    output.append(bytes[index + 1])
                    index += 2
                    continue
                }
                if byte == UInt8(ascii: "\"") { inString = false }
                index += 1
            } else if byte == UInt8(ascii: "\"") {
                inString = true
                output.append(byte)
                index += 1
            } else if byte == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "/") {
                while index < bytes.count, bytes[index] != UInt8(ascii: "\n") { index += 1 }
            } else if byte == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "*") {
                index += 2
                while index + 1 < bytes.count, !(bytes[index] == UInt8(ascii: "*") && bytes[index + 1] == UInt8(ascii: "/")) { index += 1 }
                index += 2
            } else {
                output.append(byte)
                index += 1
            }
        }
        return Data(output)
    }
}

/// Where an extension was installed from.
public enum ExtensionSource: Hashable, Codable, Sendable {
    /// The Chrome Web Store, by id. It can be installed again from there to update.
    case webStore(String)
    /// A folder, a .zip or a .crx on this Mac.
    case file(String)

    /// What `extensions.install` was given: a Chrome Web Store link or id, or a path.
    /// - Parameter home: the user's home folder, for paths starting with `~`.
    public static func parse(_ text: String, home: URL) -> ExtensionSource? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let id = ChromeWebStore.id(in: trimmed) { return .webStore(id) }
        if trimmed.hasPrefix("file://"), let url = URL(string: trimmed), url.isFileURL { return .file(url.path) }
        if trimmed == "~" { return .file(home.path) }
        if trimmed.hasPrefix("~/") { return .file(home.appendingPathComponent(String(trimmed.dropFirst(2))).path) }
        if trimmed.hasPrefix("/") { return .file(trimmed) }
        return nil
    }
}

/// Finding and downloading extensions from the Chrome Web Store.
public enum ChromeWebStore {
    /// The extension id in a Web Store link (chromewebstore.google.com/detail/name/id, or the old
    /// chrome.google.com/webstore/detail/...), or the id itself.
    public static func id(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if ExtensionID.isValid(trimmed) { return trimmed }
        guard let url = URL(string: trimmed), let host = url.host?.lowercased() else { return nil }
        let isStore = host == "chromewebstore.google.com" || (host == "chrome.google.com" && url.path.hasPrefix("/webstore"))
        guard isStore else { return nil }
        return url.pathComponents.reversed().first(where: ExtensionID.isValid)
    }

    /// The address Chrome downloads an extension's package from. It redirects to the .crx.
    /// - Parameter chromeVersion: the Chrome version to ask for; the store refuses packages to versions it thinks too old.
    public static func downloadURL(id: String, chromeVersion: String = "145.0.0.0") -> URL {
        var components = URLComponents(string: "https://clients2.google.com/service/update2/crx")!
        components.queryItems = [
            URLQueryItem(name: "response", value: "redirect"),
            URLQueryItem(name: "prodversion", value: chromeVersion),
            URLQueryItem(name: "acceptformat", value: "crx3"),
            URLQueryItem(name: "x", value: "id=\(id)&uc"),
        ]
        return components.url!
    }

    /// The extension's page in the store.
    public static func pageURL(id: String) -> URL {
        URL(string: "https://chromewebstore.google.com/detail/\(id)")!
    }
}

/// One installed extension. Its files live in a folder named after its id.
public struct InstalledExtension: Hashable, Codable, Sendable, Identifiable {
    /// 32 letters a–p, like Chrome's: the Web Store's id, the one its key gives, or a random one.
    public var id: String
    public var name: String
    public var version: String
    public var summary: String
    public var source: ExtensionSource
    public var isEnabled: Bool
    public var installedAt: Date
    public var permissions: [String]
    public var hosts: [String]

    public init(id: String, manifest: ExtensionManifest, source: ExtensionSource, isEnabled: Bool = true, installedAt: Date = Date()) {
        self.id = id
        name = manifest.name
        version = manifest.version
        summary = manifest.summary
        self.source = source
        self.isEnabled = isEnabled
        self.installedAt = installedAt
        permissions = manifest.permissions
        hosts = manifest.hosts
    }

    /// The id an extension gets: the store's, else the one its manifest key gives, else a new one.
    public static func id(for manifest: ExtensionManifest, source: ExtensionSource, packageID: String? = nil) -> String {
        if case .webStore(let id) = source { return id }
        if let packageID, ExtensionID.isValid(packageID) { return packageID }
        if let key = manifest.key, let der = Data(base64Encoded: key, options: .ignoreUnknownCharacters), !der.isEmpty {
            return ExtensionID.from(publicKey: der)
        }
        return ExtensionID.random()
    }

    /// What it can do, in a sentence for the install question and Settings.
    public var accessSummary: String {
        let everySite = hosts.contains { $0 == "<all_urls>" || $0.hasPrefix("*://*/") || $0.hasPrefix("http://*/") || $0.hasPrefix("https://*/") }
        if everySite { return "Can read and change every website you visit." }
        let sites = Set(hosts.compactMap(Self.site(of:))).sorted()
        if sites.isEmpty { return "Can't read or change websites." }
        if sites.count <= 3 { return "Can read and change \(sites.joined(separator: ", "))." }
        return "Can read and change \(sites.prefix(3).joined(separator: ", ")) and \(sites.count - 3) more sites."
    }

    /// "example.com" from "https://*.example.com/*".
    static func site(of pattern: String) -> String? {
        guard let range = pattern.range(of: "://") else { return nil }
        var host = pattern[range.upperBound...].prefix { $0 != "/" }
        if host.hasPrefix("*.") { host = host.dropFirst(2) }
        if let colon = host.firstIndex(of: ":") { host = host[..<colon] }
        return host.isEmpty || host == "*" ? nil : String(host)
    }
}

/// Every installed extension, in the order they were added. Extensions are installed for every
/// profile; each profile keeps its own extension data.
public struct InstalledExtensions: Hashable, Codable, Sendable {
    public private(set) var extensions: [InstalledExtension] = []

    public init(_ extensions: [InstalledExtension] = []) { self.extensions = extensions }

    public var enabled: [InstalledExtension] { extensions.filter(\.isEnabled) }

    /// An extension by id, by name ignoring case, or by the start of its name when only one matches.
    public func find(_ key: String) -> InstalledExtension? {
        let trimmed = key.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if let byID = extensions.first(where: { $0.id == trimmed }) { return byID }
        if let byName = extensions.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) { return byName }
        let starting = extensions.filter { $0.name.lowercased().hasPrefix(trimmed.lowercased()) }
        return starting.count == 1 ? starting[0] : nil
    }

    /// The installed extension that a package from `source` with this id must not replace: one from
    /// somewhere else. A folder or zip can carry a copied manifest `key` and so a Web Store extension's id;
    /// letting it replace that one would hand it the extension's stored data.
    public func conflict(id: String, source: ExtensionSource) -> InstalledExtension? {
        guard let existing = extensions.first(where: { $0.id == id }), existing.source != source else { return nil }
        return existing
    }

    /// Adds an extension, or replaces the one with the same id (an update). An update keeps whether it was on.
    public mutating func add(_ installed: InstalledExtension) {
        if let index = extensions.firstIndex(where: { $0.id == installed.id }) {
            var updated = installed
            updated.isEnabled = extensions[index].isEnabled
            extensions[index] = updated
        } else {
            extensions.append(installed)
        }
    }

    @discardableResult
    public mutating func remove(_ id: String) -> InstalledExtension? {
        guard let index = extensions.firstIndex(where: { $0.id == id }) else { return nil }
        return extensions.remove(at: index)
    }

    public mutating func setEnabled(_ id: String, _ on: Bool) {
        guard let index = extensions.firstIndex(where: { $0.id == id }) else { return }
        extensions[index].isEnabled = on
    }
}

/// Where an extension may send a tab: the web, a blank page, and its own pages. Not `file:`,
/// `data:` or `javascript:` addresses, which could read local files or run in another page's place.
public enum ExtensionNavigation {
    public static let extensionScheme = "webkit-extension"

    public static func allows(_ url: URL) -> Bool {
        switch url.scheme?.lowercased() {
        case "http", "https": url.host?.isEmpty == false
        case "about": url.absoluteString.lowercased() == "about:blank"
        case extensionScheme: true
        default: false
        }
    }
}

/// Turns a folder, a .zip or a .crx into an extension folder Koru keeps. Checking a .crx's
/// signatures needs the Mac, so the caller passes that step in.
public enum ExtensionInstaller {
    public enum Failure: Error, Equatable, CustomStringConvertible {
        case noManifest
        case unsigned
        case notFromWebStore
        case wrongExtension(expected: String, got: String)
        case needsDeveloperMode
        /// A folder holding a symbolic link (or anything but files and folders), at this path in it.
        case linkInFolder(String)

        public var description: String {
            switch self {
            case .linkInFolder(let path):
                "It holds a link (\(path)) to something outside it, so it wasn't installed. Copy the files themselves into the folder."
            case .noManifest: "There's no manifest.json in it, so it isn't an extension."
            case .unsigned: "Its signature doesn't match its contents, so it wasn't installed."
            case .notFromWebStore: "The Chrome Web Store didn't sign it, so it wasn't installed."
            case .wrongExtension(let expected, let got): "The Web Store sent \(got) instead of \(expected)."
            case .needsDeveloperMode:
                "Folders and .zip files aren't signed, so Koru installs them only in extension developer mode. Turn it on in Settings › Extensions."
            }
        }
    }

    /// Unpacks a .zip or a .crx into `folder`, which must not exist yet. A zip of a folder loses that
    /// outer folder, so manifest.json ends up at the top.
    /// - Parameter verify: called with the package before anything is written, when it's a .crx.
    /// - Returns: the id a .crx names, nil for a zip.
    @discardableResult
    public static func unpack(_ data: Data, to folder: URL, verify: (CRXPackage) throws -> Void) throws -> String? {
        var packageID: String?
        var zipData = data
        if CRXPackage.isCRX(data) {
            let package = try CRXPackage(data)
            try verify(package)
            packageID = package.id
            zipData = package.archive
        }
        let archive = try ZipArchive(zipData)
        let atTop = archive.entries.contains { $0.path == "manifest.json" }
        let prefix = atTop ? nil : archive.commonRoot
        guard atTop || archive.entries.contains(where: { $0.path == "\(prefix ?? "")/manifest.json" }) else { throw Failure.noManifest }
        try archive.extract(to: folder, droppingPrefix: prefix)
        return packageID
    }

    /// Copies an unpacked extension's folder to `destination`, which must not exist yet: its files and
    /// folders only. A symbolic link is refused: copied as it is, it would let the extension serve
    /// files from outside its folder as its own, like Koru's other profiles' data (EXT2-2).
    public static func copyFolder(_ source: URL, to destination: URL) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: false)
        do {
            try copyContents(of: source, to: destination, path: "")
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
    }

    private static func copyContents(of source: URL, to destination: URL, path: String) throws {
        let fileManager = FileManager.default
        for name in try fileManager.contentsOfDirectory(atPath: source.path).sorted() {
            let from = source.appendingPathComponent(name)
            let to = destination.appendingPathComponent(name)
            let inside = path.isEmpty ? name : "\(path)/\(name)"
            // Read without following a link.
            let type = try fileManager.attributesOfItem(atPath: from.path)[.type] as? FileAttributeType
            if type == .typeDirectory {
                try fileManager.createDirectory(at: to, withIntermediateDirectories: false)
                try copyContents(of: from, to: to, path: inside)
            } else if type == .typeRegular {
                try fileManager.copyItem(at: from, to: to)
            } else {
                throw Failure.linkInFolder(inside)
            }
        }
    }

    /// Reads the manifest of an unpacked extension, with names from its default locale.
    public static func manifest(in folder: URL) throws -> ExtensionManifest {
        let file = folder.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: file) else { throw Failure.noManifest }
        var messages: [String: String] = [:]
        if let locale = ExtensionManifest.defaultLocale(in: data), !locale.contains("/"), !locale.contains("..") {
            let url = folder.appendingPathComponent("_locales").appendingPathComponent(locale).appendingPathComponent("messages.json")
            if let localeData = try? Data(contentsOf: url) { messages = ExtensionManifest.messages(from: localeData) }
        }
        return try ExtensionManifest(json: data, messages: messages)
    }

    /// Moves an unpacked extension to `<store>/<id>`, replacing an older copy.
    @discardableResult
    public static func place(_ staged: URL, id: String, in store: URL) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: store, withIntermediateDirectories: true)
        let destination = store.appendingPathComponent(id, isDirectory: true)
        if fileManager.fileExists(atPath: destination.path) { try fileManager.removeItem(at: destination) }
        try fileManager.moveItem(at: staged, to: destination)
        return destination
    }
}

/// One of an extension's own commands (`commands` in its manifest), named for `extensions.command`
/// as `extension/command`: the extension's id or name, a slash, and the command's name.
public struct ExtensionCommandName: Hashable, Sendable {
    public var extensionKey: String
    public var command: String

    public init(extension extensionKey: String, command: String) {
        self.extensionKey = extensionKey
        self.command = command
    }

    /// Splits at the last slash, so an extension name may hold one. Nil without both parts.
    public init?(parsing text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let slash = trimmed.lastIndex(of: "/") else { return nil }
        let key = trimmed[..<slash].trimmingCharacters(in: .whitespaces)
        let command = trimmed[trimmed.index(after: slash)...].trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, !command.isEmpty else { return nil }
        self.init(extension: key, command: command)
    }

    public var text: String { "\(extensionKey)/\(command)" }
}

/// Keys an extension's own shortcut (`commands` in its manifest) can't take: typing, and the keys
/// every Mac app keeps for ⌘ (Quit, Close, Copy, Paste, Undo, Settings…). A shortcut runs before
/// the page and the menus see the key, so taking one would swallow it, and each press would count
/// as using the extension on the page, which opens the page to an extension that runs on click
/// (EXT2-1). Koru's own shortcuts and the menus' keys are checked besides these.
public enum ExtensionShortcuts {
    /// With ⌘ alone.
    static let commandKeys: Set<String> = [
        "a", "c", "e", "f", "g", "h", "l", "m", "n", "o", "p", "q", "r", "s", "t", "v", "w", "x", "z",
        ",", ".", "`", "tab", "space",
    ]
    /// With ⇧⌘: Redo, Find Previous, Help.
    static let shiftCommandKeys: Set<String> = ["z", "g", "/"]

    public static func isReserved(_ chord: KeyChord) -> Bool {
        let modifiers = chord.modifiers
        // Without ⌘, ⌥ or ⌃ it's typing.
        if modifiers.isDisjoint(with: [.command, .option, .control]) { return true }
        // ⌘Tab, ⌘Space and ⌃Space belong to macOS, with any other modifier too.
        if chord.key == "tab" || chord.key == "space" { return true }
        if modifiers == .command { return commandKeys.contains(chord.key) }
        if modifiers == [.command, .shift] { return shiftCommandKeys.contains(chord.key) }
        return false
    }
}
