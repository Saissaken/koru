import Foundation

// Downloads and screenshots.
extension CommandID {
    // Downloads
    public static let downloadsShow: CommandID = "downloads.show"
    public static let downloadsHide: CommandID = "downloads.hide"
    public static let downloadsList: CommandID = "downloads.list"
    public static let downloadsStart: CommandID = "downloads.start"
    public static let downloadsOpen: CommandID = "downloads.open"
    public static let downloadsReveal: CommandID = "downloads.reveal"
    public static let downloadsCancel: CommandID = "downloads.cancel"
    public static let downloadsClear: CommandID = "downloads.clear"
    // Screenshots
    public static let screenshotCapture: CommandID = "screenshot.capture"
    public static let screenshotCopyPage: CommandID = "screenshot.copyPage"
    // Downloads: resume, and where files go
    public static let downloadsResume: CommandID = "downloads.resume"
    public static let settingsDownloadFolder: CommandID = "settings.downloadFolder"
    public static let settingsAskWhereToSave: CommandID = "settings.askWhereToSave"
}

extension CommandCatalog {
    static let downloadsCommands: [CommandDescriptor] = [
        // Downloads
        .init(.libraryShow, title: "Show Library",
              summary: "Opens the Library: history by day, part of the day and site, downloads, the Archive and recently closed tabs.",
              keywords: ["history", "library", "visited", "downloads", "archive", "closed", "past"],
              arguments: [.init("section", required: false, summary: "history, downloads, archive or closed. Default: the one shown last.")],
              symbol: "books.vertical", availableToAgents: false),
        .init(.downloadsShow, title: "Downloads", summary: "Shows or hides the downloads panel.", keywords: ["files", "saved", "progress"],
              symbol: "arrow.down.circle", availableToAgents: false),
        .init(.downloadsHide, title: "Hide Downloads", summary: "Closes the downloads panel. Its close button and Esc run this.",
              keywords: ["close", "dismiss"], symbol: "xmark", showsInCommandBar: false, availableToAgents: false),
        .init(.downloadsList, title: "List Downloads", summary: "Lists downloads, newest first, with ids, files, progress and state.",
              symbol: "list.bullet", showsInCommandBar: false),
        .init(.downloadsStart, title: "Download", summary: "Downloads an address to the Downloads folder. In the command bar: the current page.",
              keywords: ["save", "file"], arguments: [.init("url", summary: "The address to download.")], symbol: "arrow.down.to.line"),
        .init(.downloadsOpen, title: "Open Download", summary: "Opens a finished download with its app.", keywords: ["file", "launch"],
              arguments: [.init("id", summary: "The download id from downloads.list.")], symbol: "doc", availableToAgents: false),
        .init(.downloadsReveal, title: "Show Download in Finder", summary: "Shows a download's file in Finder.", keywords: ["finder", "folder", "reveal"],
              arguments: [.init("id", summary: "The download id from downloads.list.")], symbol: "folder", availableToAgents: false),
        .init(.downloadsCancel, title: "Cancel Download", summary: "Stops a download in progress.", keywords: ["stop", "abort"],
              arguments: [.init("id", summary: "The download id from downloads.list.")], symbol: "xmark.circle", isDestructive: true),
        .init(.downloadsClear, title: "Clear Downloads", summary: "Removes finished, failed and cancelled downloads from the list. Files stay.",
              keywords: ["downloads", "remove", "empty"], symbol: "trash", availableToAgents: false, isDestructive: true),
        // Screenshots
        .init(.screenshotCapture, title: "Take Screenshot",
              summary: "Copies a PNG of part of the page to the clipboard and returns it. Without mode, lets you drag over an area or click an element. mode=area takes x, y, width and height in CSS pixels of the viewport (without them, what the tab shows); mode=element takes a CSS selector; mode=page takes the whole scrolling page.",
              keywords: ["screenshot", "capture", "snapshot", "picture", "image", "clipboard", "copy", "area", "element", "grab"],
              arguments: [.init("mode", required: false, summary: "area, element or page. Default: pick on screen."),
                          .init("selector", required: false, summary: "With mode=element: a CSS selector."),
                          .init("x", .integer, required: false, summary: "With mode=area: left edge, in CSS pixels of the viewport."),
                          .init("y", .integer, required: false, summary: "With mode=area: top edge, in CSS pixels of the viewport."),
                          .init("width", .integer, required: false, summary: "With mode=area: width in CSS pixels."),
                          .init("height", .integer, required: false, summary: "With mode=area: height in CSS pixels."),
                          .init("id", required: false, summary: "The tab id. Default: the current tab (an agent's own tab for agents).")],
              symbol: "camera.viewfinder"),
        .init(.screenshotCopyPage, title: "Copy Screenshot of Full Page",
              summary: "Copies a PNG of the whole scrolling page to the clipboard and returns it.",
              keywords: ["screenshot", "capture", "full page", "whole page", "long", "scrolling", "picture", "image", "clipboard"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab (an agent's own tab for agents).")],
              symbol: "doc.on.clipboard"),
        // Downloads: resume, and where files go
        .init(.downloadsResume, title: "Resume Download", summary: "Starts a failed or cancelled download again (Retry), in the profile it was downloaded in, from where it stopped when possible, otherwise from the start.",
              keywords: ["retry", "restart", "continue", "again"],
              arguments: [.init("id", summary: "The download id from downloads.list.")], symbol: "arrow.clockwise.circle"),
        .init(.settingsDownloadFolder, title: "Download Folder…", summary: "Chooses the folder downloads are saved in. Without a path, asks with a folder panel.",
              keywords: ["downloads", "folder", "save", "location", "destination"],
              arguments: [.init("path", required: false, summary: "An absolute folder path, or ~/… . Default: choose in a panel.")],
              symbol: "folder.badge.gearshape", availableToAgents: false),
        .init(.settingsAskWhereToSave, title: "Ask Where to Save Downloads", summary: "Whether each download asks where to save its file.",
              keywords: ["downloads", "save as", "ask", "location", "destination"],
              arguments: [.init("enabled", .boolean, required: false, summary: "On or off. Default: the opposite of now.")],
              symbol: "questionmark.folder", availableToAgents: false),
    ]
}
