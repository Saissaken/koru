import Foundation

/// Decides whether what the user typed is an address or a search.
public enum AddressInput {
    public enum Resolution: Equatable, Sendable {
        case url(URL)
        case search(String)
    }

    private static let explicitSchemes = ["http://", "https://", "file://", "about:", "data:"]

    public static func resolve(_ raw: String) -> Resolution? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        // An address pasted from an email or a document still opens: quotes or angle brackets
        // around it, or wrapped over lines. Only when what's left is an address, so a search
        // for "an exact phrase" keeps its quotes.
        let unwrapped = unwrapped(text)
        if unwrapped != text, case .url(let url)? = resolveTrimmed(unwrapped) { return .url(url) }
        return resolveTrimmed(text)
    }

    /// ⌃Return in the command bar: "apple" opens www.apple.com, like Chrome. Nil for anything
    /// that isn't a single word.
    public static func completedDomain(_ raw: String) -> URL? {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard (1...63).contains(word.count), !word.hasPrefix("-"), !word.hasSuffix("-"),
              word.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return nil }
        // Built from parts: whatever the person types, not a host Koru contacts by itself.
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = ["www", word, "com"].joined(separator: ".")
        return parts.url
    }

    private static let wrappingPairs: [(Character, Character)] = [
        ("<", ">"), ("\"", "\""), ("'", "'"), ("\u{201C}", "\u{201D}"), ("\u{2018}", "\u{2019}"), ("\u{00AB}", "\u{00BB}"),
    ]

    /// Strips quotes and angle brackets around the text and joins an http(s) address that was
    /// wrapped over several lines.
    static func unwrapped(_ text: String) -> String {
        var text = text
        while text.count >= 2, let first = text.first, let last = text.last,
              wrappingPairs.contains(where: { $0.0 == first && $0.1 == last }) {
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard text.contains(where: \.isNewline) else { return text }
        let joined = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.joined()
        let lower = joined.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://"), !joined.contains(where: \.isWhitespace) else { return text }
        return joined
    }

    private static func resolveTrimmed(_ text: String) -> Resolution? {
        let lower = text.lowercased()
        if explicitSchemes.contains(where: { lower.hasPrefix($0) }) {
            return URL(string: text).map(Resolution.url) ?? .search(text)
        }
        if text.contains(where: \.isWhitespace) { return .search(text) }

        let hostAndPort = text.prefix { !"/?#".contains($0) }
        let host = String(hostAndPort.split(separator: ":", maxSplits: 1).first ?? "").lowercased()
        let local = host == "localhost" || isIPv4(host) || host.hasSuffix(".local")
        guard local || looksLikeDomain(host), let url = URL(string: (local ? "http://" : "https://") + text) else {
            return .search(text)
        }
        return .url(url)
    }

    public static func url(for text: String, searchEngine: SearchEngine) -> URL? {
        switch resolve(text) {
        case .url(let url): url
        case .search(let query): searchEngine.url(for: query)
        case nil: nil
        }
    }

    private static func isIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { UInt8($0) != nil }
    }

    private static func looksLikeDomain(_ host: String) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, let tld = labels.last, tld.count >= 2, tld.allSatisfy(\.isLetter) else { return false }
        return labels.allSatisfy { label in
            !label.isEmpty && !label.hasPrefix("-") && !label.hasSuffix("-")
                && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
    }
}
