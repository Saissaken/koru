import BrowserCore
import WebKit

/// Developer tools that read the page: its network requests, for `page.network`.
extension PageController {
    /// The page's requests from its resource timing, read in the agents' script world so the
    /// page can't see or change the call. Empty when the page has none or can't run scripts.
    public func networkEntries() async -> [NetworkEntry] {
        NetworkReport.entries(fromJSON: await pageValue(NetworkReport.pageScript, in: Self.agentWorld))
    }

    /// The HTTP status of the page itself, which resource timing doesn't give in WebKit.
    public var documentStatus: Int? { mainFrameStatus ?? loadedPageStatus }
}
