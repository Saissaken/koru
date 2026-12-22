import Foundation

// Raw files shown formatted (`TextViewer`): the Viewer feature declares these
// (`BrowserFeature.commands`), so they're in the catalog, ⌘T and MCP only while the feature is in the app (AR-10).
extension CommandID {
    public static let viewerToggleRaw: CommandID = "viewer.toggleRaw"
}

public enum ViewerCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.viewerToggleRaw, title: "Show File Raw or Formatted",
              summary: "In a tab showing a Markdown, JSON, CSV or code file, switches between the formatted view and the file's raw text.",
              keywords: ["raw", "source", "formatted", "markdown", "json", "csv", "viewer", "pretty"],
              symbol: "curlybraces", availableToAgents: false),
    ]
}
