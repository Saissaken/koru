import Foundation

/// What a file input accepts (`<input type=file accept="image/*,.pdf">`), read from its `accept`
/// attribute so the open panel can show only those files.
public enum FileAcceptFilter {
    public enum Kind: Equatable, Sendable {
        /// `image/*`, `audio/*` or `video/*`.
        case anyOf(String)
        /// A full MIME type, like `application/pdf`.
        case mimeType(String)
        /// A file name extension without the dot, like `pdf`.
        case fileExtension(String)
    }

    /// The kinds the page asked for, from WebKit's MIME types and extensions. Nil means any file:
    /// nothing asked, or something Koru can't read (then filtering could hide the file you want).
    public static func kinds(mimeTypes: [String], fileExtensions: [String]) -> [Kind]? {
        var kinds: [Kind] = []
        for raw in mimeTypes {
            let type = raw.trimmingCharacters(in: .whitespaces).lowercased()
            guard !type.isEmpty else { continue }
            let parts = type.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
            if parts[1] == "*" {
                guard ["image", "audio", "video"].contains(String(parts[0])) else { return nil }
                kinds.append(.anyOf(String(parts[0])))
            } else {
                kinds.append(.mimeType(type))
            }
        }
        for raw in fileExtensions {
            var name = raw.trimmingCharacters(in: .whitespaces).lowercased()
            if name.hasPrefix(".") { name.removeFirst() }
            guard !name.isEmpty else { continue }
            guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "." }) else { return nil }
            kinds.append(.fileExtension(name))
        }
        var unique: [Kind] = []
        for kind in kinds where !unique.contains(kind) { unique.append(kind) }
        return unique.isEmpty ? nil : unique
    }
}
