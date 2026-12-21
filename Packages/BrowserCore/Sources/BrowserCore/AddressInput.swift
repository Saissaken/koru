import Foundation

/// Decides whether what the user typed is an address or a search.
public enum AddressInput {
    public enum Resolution: Equatable, Sendable {
        case url(URL)
        case search(String)
    }

    private static let explicitSchemes = ["http://", "https://", "file://", "about:", "data:"]

    /// Spaces, line breaks and the invisible characters a paste can bring along (a byte order
    /// mark, zero-width spaces and joiners): text made only of these is nothing typed.
    static let blank = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}\u{200B}\u{200C}\u{200D}\u{2060}\u{180E}"))

    public static func resolve(_ raw: String) -> Resolution? {
        let text = raw.trimmingCharacters(in: blank)
        guard !text.isEmpty else { return nil }
        // An address pasted from an email or a document still opens: quotes or angle brackets
        // around it, or wrapped over lines. Only when what's left is an address, so a search
        // for "an exact phrase" keeps its quotes.
        let unwrapped = unwrapped(text)
        if unwrapped != text, case .url(let url)? = resolveTrimmed(unwrapped) { return .url(url) }
        return resolveTrimmed(text)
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
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: blank)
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
        // "localhost:@example.com" names example.com, not localhost: user info isn't typed as an address.
        if hostAndPort.contains("@") { return .search(text) }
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

    /// An address as the command bar shows it: host and path, without the scheme, "www.", the
    /// query or a lone "/". Addresses without a host (file:, about:) stay as they are.
    public static func display(_ url: URL) -> String {
        guard let host = url.host, !host.isEmpty else { return url.absoluteString }
        let site = HostName.withoutWWW(host)
        let path = url.path
        return path.isEmpty || path == "/" ? site : site + path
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
