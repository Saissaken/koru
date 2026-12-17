import Foundation

/// `tabs.pasteAndGo` (⌥⌘V): what the clipboard's text opens. A web address, even one wrapped over
/// lines or in quotes, opens; anything else is searched as one line: an address followed by words,
/// and `data:` or `file:` text a page may have put there. Pure, so it's tested on Linux.
public enum PasteAndGo {
    /// Longer text is a document, not an address or a search.
    public static let maxLength = 2048

    /// The page to open or the words to search, or nil when the clipboard has nothing worth opening.
    public static func target(from clipboard: String?) -> AddressInput.Resolution? {
        guard let raw = clipboard?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty, raw.count <= maxLength else { return nil }
        if case .url(let url)? = AddressInput.resolve(raw), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
           !AddressInput.unwrapped(raw).contains(where: \.isWhitespace) {
            return .url(url)
        }
        return .search(raw.split(whereSeparator: \.isWhitespace).joined(separator: " "))
    }
}
