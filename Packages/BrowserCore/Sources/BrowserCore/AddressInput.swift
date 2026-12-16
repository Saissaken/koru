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
