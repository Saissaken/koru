import Foundation

/// What a page may do to interrupt you by itself: JavaScript dialogs (`alert`, `confirm`,
/// `prompt`) and downloads it starts without being asked. One per tab, kept while the tab stays
/// on the same site, so `for (;;) alert()` or a reload loop can't lock the window, and a page
/// can't drop hundreds of files in Downloads.
public struct PageInterruptions: Sendable, Equatable {
    /// Downloads a page may start before Koru asks "Allow … to download several files?".
    public static let downloadsWithoutAsking = 1

    public private(set) var dialogsShown = 0
    /// The person ticked "Don't show more dialogs from this page".
    public private(set) var dialogsBlocked = false
    public private(set) var downloadsStarted = 0
    /// The answer to the "several files" question, once given.
    public private(set) var severalDownloads: Bool?
    /// The site these counts belong to.
    public private(set) var site: String?

    public init() {}

    public enum DialogOutcome: Equatable, Sendable {
        /// Don't show it: the person blocked the page's dialogs, or an agent got enough of them.
        case refuse
        /// Show it; from the second one on, with a "Don't show more dialogs" box.
        case show(offersToBlock: Bool)
        /// Keep the page waiting for the agent working in it to answer (`AgentDialog`).
        case holdForAgent
        /// Keep the page waiting, with a dot on its tab, until you go back to the tab; then ask again.
        case waitUntilShown
    }

    /// A page wants to show a dialog. Pages that aren't on screen never show one: their dialog
    /// would block the whole app over another tab. It waits until you open the tab instead (the
    /// page waits with it, so a dialog loop waits too). An agent working in such a page answers
    /// it, up to `AgentDialog.maxPerSite` of them.
    public mutating func dialog(isOnScreen: Bool, agentIsWorking: Bool = false) -> DialogOutcome {
        guard !dialogsBlocked else { return .refuse }
        guard isOnScreen else {
            guard agentIsWorking else { return .waitUntilShown }
            guard dialogsShown < AgentDialog.maxPerSite else { return .refuse }
            dialogsShown += 1
            return .holdForAgent
        }
        dialogsShown += 1
        return .show(offersToBlock: dialogsShown > 1)
    }

    public mutating func blockDialogs() { dialogsBlocked = true }

    public enum DownloadOutcome: Equatable, Sendable {
        case allow
        case refuse
        /// Ask the person; only for a page on screen.
        case ask
    }

    /// A page started a download by itself.
    public mutating func download(isOnScreen: Bool) -> DownloadOutcome {
        if severalDownloads == false { return .refuse }
        if downloadsStarted < Self.downloadsWithoutAsking || severalDownloads == true {
            downloadsStarted += 1
            return .allow
        }
        return isOnScreen ? .ask : .refuse
    }

    public mutating func answerSeveralDownloads(_ allow: Bool) {
        severalDownloads = allow
        if allow { downloadsStarted += 1 }
    }

    /// A page committed. A new site starts over; the same site (a reload, a link within it) keeps
    /// its counts, so reloading itself doesn't give a page a fresh set. `startedByKoru`: you typed
    /// or chose the address, which always starts over.
    public mutating func pageDidCommit(host: String?, startedByKoru: Bool) {
        let next = host.map { SiteAddress.site(of: $0) }
        if startedByKoru || next != site { self = PageInterruptions() }
        site = next
    }
}
