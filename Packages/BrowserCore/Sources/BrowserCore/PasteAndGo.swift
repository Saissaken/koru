import Foundation

/// `tabs.pasteAndGo` (⌥⌘V): what the clipboard's text opens. An address, even one wrapped over
/// lines or in quotes, opens as it is; other text is searched as one line. Pure, so it's tested on Linux.
public enum PasteAndGo {
    /// Longer text is a document, not an address or a search.
    public static let maxLength = 2048

    /// The text to open, or nil when the clipboard has none worth opening.
    public static func text(from clipboard: String?) -> String? {
        guard let raw = clipboard?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty, raw.count <= maxLength else { return nil }
        if case .url? = AddressInput.resolve(raw) { return raw }
        return raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
