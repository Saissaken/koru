import BrowserCore
import Foundation
import WebEngine

/// Sound, and Back and Forward history.
///
/// Media keys and Control Center's Now Playing are WebKit's own: it hands them to the media that
/// started playing last, in any tab. Koru keeps the same tab in `mediaFocus`, so ⌘T "Play or Pause
/// Media" and "Go to Tab Playing Sound" act on the tab you hear, not the one in front.
extension BrowserModel {
    func watchMedia(of session: ProfileSession) {
        session.onSoundChange = { [weak self] tab, playing in
            guard let self, !agent.tabs.contains(tab) else { return }
            mediaFocus.update(tab, isPlaying: playing)
        }
    }

    /// The tab media controls act on, while it's still open and awake.
    private func mediaTarget() -> (session: ProfileSession, tab: Tab.ID, page: PageController)? {
        let sessions = liveSessions
        mediaFocus.keep(only: Set(sessions.flatMap { $0.tabs.tabs.map(\.id) }))
        guard let tab = mediaFocus.target else { return nil }
        for session in sessions {
            if let page = session.awakePage(tab) { return (session, tab, page) }
        }
        mediaFocus.forget(tab)
        return nil
    }

    func runMedia(_ invocation: CommandInvocation) async throws -> CommandResult {
        guard let target = mediaTarget() else { throw CommandError.unavailable("No tab has played sound yet.") }
        switch invocation.id {
        case .mediaPlayPause:
            let playing = await target.page.playOrPauseMedia()
            return CommandResult(playing ? String(localized: "Playing.") : String(localized: "Paused."))
        case .mediaShowPlaying:
            if target.session !== privateSession, target.session.profileID != profiles.activeID { switchProfile(to: target.session.profileID) }
            select(target.tab)
            return CommandResult()
        default:
            throw CommandError.unavailable("\(invocation.id) isn't a media command.")
        }
    }

    /// Pops the current tab's video out into a floating window, or puts it back. With no video
    /// in front, the tab you hear, so a video playing behind other tabs can float too.
    func togglePictureInPicture() async -> CommandResult {
        var outcome = PictureInPicture.Outcome.noVideo
        if let page = selectedPage { outcome = await page.togglePictureInPicture() }
        if outcome == .noVideo, let target = mediaTarget(), target.page !== selectedPage {
            outcome = await target.page.togglePictureInPicture()
        }
        let message = switch outcome {
        case .opened: String(localized: "Video in Picture in Picture.")
        case .closed: String(localized: "Picture in Picture closed.")
        case .noVideo: String(localized: "No video on this page.")
        case .refused: String(localized: "This site doesn't allow Picture in Picture.")
        }
        return CommandResult(message)
    }

    /// `media.speedUp`, `media.slowDown`, `media.resetSpeed`: the video in front, else the tab you
    /// hear. The new speed shows for a moment.
    func changeVideoSpeed(_ invocation: CommandInvocation) async throws -> CommandResult {
        let change: VideoSpeed.Change = switch invocation.id {
        case .mediaSpeedUp: .faster
        case .mediaSlowDown: .slower
        default: .reset
        }
        var rate: Double?
        if let page = selectedPage { rate = await page.changeVideoSpeed(change) }
        if rate == nil, let target = mediaTarget(), target.page !== selectedPage { rate = await target.page.changeVideoSpeed(change) }
        guard let rate else { throw CommandError.unavailable("No video on this page.") }
        let label = VideoSpeed.label(rate)
        showToast(label, symbol: "gauge.with.dots.needle.67percent")
        return CommandResult(label)
    }

    // MARK: Back and forward history

    /// The selected tab's earlier and later pages, for the menu on Back and Forward.
    public var selectedHistory: (back: [BackForwardItem], forward: [BackForwardItem]) {
        selectedPage?.historyEntries ?? ([], [])
    }

    /// ⌘T entries for `page.goToHistory`: every earlier and later page of the current tab.
    var historyChoices: [CommandChoice] {
        let (back, forward) = selectedHistory
        return (back + forward).map { entry in
            let title = entry.offset < 0 ? String(localized: "Back to \(entry.title)") : String(localized: "Forward to \(entry.title)")
            return CommandChoice(.integer(entry.offset), title: title, keywords: [entry.url.host() ?? ""])
        }
    }

    func runHistory(_ invocation: CommandInvocation, on page: PageController) throws -> CommandResult {
        if invocation.id == .pageHistory {
            let (back, forward) = page.historyEntries
            return try .json(TabHistoryInfo(back: back, forward: forward))
        }
        let offset = invocation.integer("offset") ?? 0
        guard page.go(by: offset) else { throw CommandError.invalidValue("offset", String(offset)) }
        return CommandResult()
    }

    /// ⌘-click Back or Forward: that page opens in a new tab below, in the background, like a
    /// ⌘-clicked link, and this tab stays on its page.
    func openHistoryInNewTab(_ offset: Int) throws -> CommandResult {
        let session = session
        let page = try requirePage()
        guard let id = session.tabs.selectedID, let tab = session.tabs.tab(id),
              let copy = BackForwardMenu.newTab(at: offset, in: page.historyEntries, from: tab) else {
            throw CommandError.invalidValue("offset", String(offset))
        }
        let opened = session.tabs.open(copy, openedBy: id, selecting: false)
        // Start loading now, not when the window next lays out the new tab.
        _ = session.page(for: opened)
        session.scheduleSave()
        return try .json(tabInfos(of: session).first { $0.id == opened })
    }
}

/// `page.history`'s answer.
struct TabHistoryInfo: Encodable {
    var back: [BackForwardItem]
    var forward: [BackForwardItem]
}

extension BrowserModel {
    static let mediaCommands = [
        CommandRunner([.mediaPlayPause, .mediaShowPlaying]) { model, invocation, _ in try await model.runMedia(invocation) },
        CommandRunner([.mediaPictureInPicture]) { model, _, _ in await model.togglePictureInPicture() },
        CommandRunner([.mediaSpeedUp, .mediaSlowDown, .mediaResetSpeed]) { model, invocation, _ in try await model.changeVideoSpeed(invocation) },
    ]
}
