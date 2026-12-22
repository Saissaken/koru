import Foundation

// Reader mode: the Reader feature declares these (`BrowserFeature.commands`), so they're in the
// catalog, ⌘T and MCP only while the feature is in the app (AR-10).
extension CommandID {
    public static let readerToggle: CommandID = "reader.toggle"
}

public enum ReaderCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.readerToggle, title: "Reader Mode", summary: "Shows the current page as a clean, readable article, or the original page again.",
              keywords: ["read", "article", "clean", "reader"], symbol: "doc.plaintext", availableToAgents: false),
    ]
}
