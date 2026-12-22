import Foundation

// The page: reload, zoom, developer tools, back and forward history and media.
extension CommandID {
    // Page
    public static let pageReload: CommandID = "page.reload"
    public static let pageBack: CommandID = "page.back"
    public static let pageForward: CommandID = "page.forward"
    public static let pageStop: CommandID = "page.stop"
    public static let pageZoomIn: CommandID = "page.zoomIn"
    public static let pageZoomOut: CommandID = "page.zoomOut"
    public static let pageActualSize: CommandID = "page.actualSize"
    public static let pageInspect: CommandID = "page.inspect"
    public static let pageConsole: CommandID = "page.console"
    public static let devShowConsole: CommandID = "dev.showConsole"
    public static let devEmptyCaches: CommandID = "dev.emptyCaches"
    public static let devDisableCaches: CommandID = "dev.disableCaches"
    public static let devResponsive: CommandID = "dev.responsive"
    public static let devMode: CommandID = "dev.mode"
    public static let pageNetwork: CommandID = "page.network"
    // Back and forward history
    public static let pageHistory: CommandID = "page.history"
    public static let pageGoToHistory: CommandID = "page.goToHistory"
    // Media
    public static let mediaPlayPause: CommandID = "media.playPause"
    public static let mediaShowPlaying: CommandID = "media.showPlaying"
    public static let mediaPictureInPicture: CommandID = "media.pictureInPicture"
}

extension CommandCatalog {
    static let pageAndMediaCommands: [CommandDescriptor] = [
        // Page
        .init(.pageReload, title: "Reload Page", summary: "Reloads the current page.", keywords: ["refresh"], symbol: "arrow.clockwise"),
        .init(.pageBack, title: "Back", summary: "Goes back in the current tab.", symbol: "chevron.backward"),
        .init(.pageForward, title: "Forward", summary: "Goes forward in the current tab.", symbol: "chevron.forward"),
        .init(.pageStop, title: "Stop Loading", summary: "Stops loading the current page.", keywords: ["cancel", "halt"],
              symbol: "xmark", availableToAgents: false),
        .init(.pageZoomIn, title: "Zoom In", summary: "Makes the page bigger.", keywords: ["bigger", "larger"], symbol: "plus.magnifyingglass", availableToAgents: false),
        .init(.pageZoomOut, title: "Zoom Out", summary: "Makes the page smaller.", keywords: ["smaller"], symbol: "minus.magnifyingglass", availableToAgents: false),
        .init(.pageActualSize, title: "Actual Size", summary: "Resets the page zoom.", keywords: ["zoom", "reset"], symbol: "1.magnifyingglass", availableToAgents: false),
        .init(.pageInspect, title: "Inspect Element", summary: "Opens the Web Inspector for the current page: elements, console, network, sources.",
              keywords: ["inspector", "developer", "devtools", "console", "view source", "html"], symbol: "hammer", availableToAgents: false),
        .init(.pageConsole, title: "Page Console", summary: "The latest lines a tab wrote to its JavaScript console, with uncaught errors, oldest first, as JSON. Default: the agent's current tab.",
              arguments: [.init("id", required: false, summary: "The tab id."),
                          .init("level", required: false, summary: "Only this level and worse: debug, log, warn or error."),
                          .init("limit", .integer, required: false, summary: "At most this many lines. Default 50, at most 300."),
                          .init("clear", .boolean, required: false, summary: "Forget the lines after reading them. Default false.")],
              symbol: "terminal", showsInCommandBar: false),
        .init(.devShowConsole, title: "Show JavaScript Console", summary: "Opens the Web Inspector at its console for the current page.",
              keywords: ["console", "javascript", "developer", "devtools", "errors", "log"], symbol: "terminal", availableToAgents: false),
        .init(.devEmptyCaches, title: "Empty Caches", summary: "Removes cached pages, images and scripts of the active profile. Cookies and sign-ins stay.",
              keywords: ["cache", "developer", "reload", "clear", "stale"], symbol: "trash", availableToAgents: false),
        .init(.devDisableCaches, title: "Disable Caches",
              summary: "Turns caches off or on until you quit: every page loads fresh, as when the Web Inspector ignores the cache. Without on, it switches.",
              keywords: ["cache", "developer", "fresh", "stale", "no cache", "inspector"],
              arguments: [.init("on", .boolean, required: false, summary: "true turns caches off, false back on. Default: the other way.")],
              symbol: "arrow.triangle.2.circlepath", availableToAgents: false),
        .init(.devMode, title: "Developer Mode for Localhost",
              summary: "Turns developer mode on or off: pages served from this Mac (localhost) show their full address, a colored border, their console errors, device sizes and a QR code for your phone.",
              keywords: ["developer", "localhost", "dev server", "qr", "phone", "local"],
              arguments: [.init("on", .boolean, required: false, summary: "true or false; without it, switches.")],
              symbol: "hammer.circle", availableToAgents: false),
        .init(.devResponsive, title: "Responsive Design Mode",
              summary: "Shows the current page at an iPhone or iPad size, centered; iPhones also get mobile pages. Without arguments, it switches iPhone size on or off.",
              keywords: ["responsive", "mobile", "iphone", "ipad", "device", "viewport", "screen size", "developer"],
              arguments: [.init("device", required: false, summary: "iphone, iphone-se, iphone-max, ipad, ipad-landscape, or off."),
                          .init("width", .integer, required: false, summary: "A size of your own, in points, with height."),
                          .init("height", .integer, required: false, summary: "A size of your own, in points, with width.")],
              symbol: "iphone", availableToAgents: false),
        .init(.pageNetwork, title: "Page Network Requests",
              summary: "What a tab loaded: each request's address, type, timing, size, cache and status, oldest first, as JSON. Default: the agent's current tab.",
              arguments: [.init("id", required: false, summary: "The tab id."),
                          .init("type", required: false, summary: "Only this kind: navigation, script, img, css, fetch, xmlhttprequest, link..."),
                          .init("contains", required: false, summary: "Only addresses with this text."),
                          .init("since", .integer, required: false, summary: "Only requests that started after this time, in ms since 1970: the last start you read."),
                          .init("failed", .boolean, required: false, summary: "Only HTTP errors. Default false."),
                          .init("limit", .integer, required: false, summary: "At most this many, the newest. Default 50, at most 500.")],
              symbol: "network", showsInCommandBar: false),
        // Back and forward history
        .init(.pageHistory, title: "Back and Forward History",
              summary: "The current tab's earlier and later pages, nearest first, as JSON. Each has the offset page.goToHistory takes.",
              keywords: ["back", "forward", "history"], arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "clock.arrow.circlepath", showsInCommandBar: false),
        .init(.pageGoToHistory, title: "Go Back or Forward To",
              summary: "Jumps several pages back or forward in the current tab: -1 is Back, 1 is Forward. Hold or right-click Back and Forward for the same list; ⌘-click Back or Forward opens the page in a new tab.",
              keywords: ["back", "forward", "history", "earlier", "previous page", "new tab"],
              arguments: [.init("offset", .integer, summary: "Steps from the current page, from page.history: negative goes back, positive forward."),
                          .init("newTab", .boolean, required: false, summary: "true opens that page in a new tab below, in the background, and this tab stays where it is. Default false.")],
              symbol: "clock.arrow.circlepath"),
        // Media
        .init(.mediaPlayPause, title: "Play or Pause Media",
              summary: "Pauses or resumes the tab that played sound last, even when it isn't in front, like the media keys.",
              keywords: ["music", "sound", "audio", "video", "pause", "resume", "play", "now playing"],
              symbol: "playpause", availableToAgents: false),
        .init(.mediaShowPlaying, title: "Go to Tab Playing Sound",
              summary: "Switches to the tab that played sound last, in any profile.",
              keywords: ["music", "sound", "audio", "video", "now playing", "speaker", "noise"],
              symbol: "speaker.wave.2", availableToAgents: false),
        .init(.mediaPictureInPicture, title: "Picture in Picture",
              summary: "Pops the current tab's video out into a floating window that stays on top, or puts it back. With no video in front, the tab that played sound last.",
              keywords: ["pip", "video", "float", "floating", "pop out", "mini player", "window", "watch"],
              symbol: "pip", availableToAgents: false),
    ]
}
