import AppKit
import BrowserCore
import Foundation

/// Watched pages: `watch.*` commands, ⌘T "watch price below 80", and the notification's click.
extension BrowserModel {
    func connectPageWatcher() {
        pageWatcher.dataStore = { [weak self] id in
            guard let self, profiles.profile(id) != nil else { return nil }
            return session(for: id).dataStore
        }
        pageWatcher.notify = { watch, outcome in
            WebNotificationCenter.shared.postWatch(watch, body: PageWatcher.describe(outcome))
        }
        WebNotificationCenter.shared.onOpenWatched = { [weak self] profile, url in
            self?.openWatchedPage(url, in: profile)
        }
        pageWatcher.start(profiles: Set(profiles.profiles.map(\.id)))
    }

    func runPageWatch(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        // Agents see, check and remove only the watches agents added, never the user's.
        let isAgent = source.isAgent
        let mine = { (watch: PageWatch) in !isAgent || watch.addedByAgent == true }
        switch invocation.id {
        case .watchAdd:
            return try await addWatch(invocation, from: source)
        case .watchList:
            return try .json(pageWatcher.list.watches.filter(mine).map(WatchInfo.init))
        case .watchRemove:
            guard let raw = invocation.string("id"), let id = UUID(uuidString: raw), pageWatcher.list.watch(id).map(mine) == true,
                  let removed = pageWatcher.remove(id) else {
                throw CommandError.invalidValue("watch id", invocation.string("id") ?? "")
            }
            if !source.isAgent { showToast(String(localized: "Stopped Watching"), symbol: "bell.slash") }
            return CommandResult(String(localized: "Stopped watching \(removed.url.absoluteString)."))
        case .watchCheck:
            guard pageWatcher.list.active.contains(where: mine) else { throw CommandError.unavailable("No page is being watched.") }
            let results = await pageWatcher.checkDue(everything: true, where: mine)
            if !source.isAgent { showToast(String(localized: "Checked Watched Pages"), symbol: "bell.badge") }
            return try .json(results)
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
    }

    private func addWatch(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        // A private window leaves no trace, so it can't leave a page being checked either.
        if !source.isAgent, isPrivate { throw CommandError.unavailable("Private windows can't watch pages.") }
        let profileID = source.isAgent ? profiles.agentWorkspaceID : profiles.activeID
        let workspace = session(for: profileID)
        let focus = source.isAgent ? agents.activity.focus : workspace.tabs.selectedID
        let current = focus.flatMap { workspace.tabs.tab($0) }
        let url: URL
        if let raw = invocation.string("url"), !raw.isEmpty {
            guard let parsed = URL(string: raw), ["http", "https"].contains(parsed.scheme?.lowercased() ?? "") else {
                throw CommandError.invalidValue("web address", raw)
            }
            url = parsed
        } else {
            guard let open = current?.url, ["http", "https"].contains(open.scheme?.lowercased() ?? "") else {
                throw CommandError.unavailable("Open a web page first, or give its address.")
            }
            url = open
        }
        // The page on screen is the first baseline, so the first check can already tell a change.
        var baseline = ""
        var title = url.host ?? url.absoluteString
        if let current, current.url == url {
            title = current.displayTitle
            if let page = workspace.awakePage(current.id) { baseline = PageWatchText.normalized(await page.visibleText(limit: 100_000)) }
        }
        let watch = PageWatch(url: url, title: title, profileID: profileID, condition: invocation.string("condition"),
                              everyMinutes: invocation.integer("everyMinutes") ?? PageWatch.defaultMinutes, baseline: baseline,
                              addedByAgent: source.isAgent)
        guard pageWatcher.add(watch) else {
            throw CommandError.unavailable("Koru watches at most \(PageWatchList.maxWatches) pages. Stop watching one first.")
        }
        WebNotificationCenter.shared.requestAuthorization()
        if !source.isAgent { showToast(String(localized: "Watching This Page"), symbol: "bell.badge") }
        return try .json(WatchInfo(watch))
    }

    /// ⌘T "watch price below 80" or "notify me when it's back in stock": one line that watches
    /// the current page for what was typed.
    func typedWatchSuggestion(for text: String) -> CommandSuggestion? {
        guard !isPrivate, let condition = PageWatchRequest.condition(fromTyped: text),
              let url = tabs.selected?.url, ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let descriptor = commands.descriptor(.watchAdd) else { return nil }
        return .command(CommandEntry(
            invocation: CommandInvocation(.watchAdd, ["condition": .string(condition)]), descriptor: descriptor,
            choiceTitle: String(localized: "Watch This Page: \(condition)"), keywords: []
        ))
    }

    /// ⌘T lines to stop watching each page.
    var watchChoices: [CommandChoice] {
        pageWatcher.list.watches.map { watch in
            let what = watch.condition.map { " · \($0)" } ?? ""
            return CommandChoice(.string(watch.id.uuidString), title: String(localized: "Stop Watching \(watch.title)\(what)"),
                                 keywords: [watch.url.host ?? "", watch.title])
        }
    }

    /// A watch notification was clicked: its page, in its profile, in a tab already showing it if there is one.
    private func openWatchedPage(_ url: URL, in profile: Profile.ID) {
        guard profiles.profile(profile) != nil else { return }
        // In a private window, the page waits in its profile for when you leave it.
        if isPrivate {
            session(for: profile).open(url, inNewTab: true)
        } else {
            if profiles.activeID != profile { switchProfile(to: profile) }
            if let tab = tabs.tabs.first(where: { $0.url == url }) {
                select(tab.id)
            } else {
                session.open(url, inNewTab: true)
            }
        }
        NSApp.activate()
        NSApp.windows.first { $0.isVisible && $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    }
}

/// A watched page, for `watch.list` and agents.
struct WatchInfo: Encodable {
    var id: UUID
    var url: URL
    var title: String
    var condition: String?
    /// How Koru reads the condition: "rules" when its own rules can, "on-device model" otherwise.
    var judgedBy: String
    var everyMinutes: Int
    var lastCheckedAt: Date?
    var nextCheckAt: Date?
    var notifiedAt: Date?
    /// The condition was met; Koru stopped checking.
    var isFinished: Bool

    init(_ watch: PageWatch) {
        id = watch.id
        url = watch.url
        title = watch.title
        condition = watch.condition
        judgedBy = watch.rule.isStructured ? "rules" : "on-device model, or any change without it"
        everyMinutes = watch.everyMinutes
        lastCheckedAt = watch.lastCheckedAt
        nextCheckAt = watch.isFinished ? nil : watch.nextCheck
        notifiedAt = watch.notifiedAt
        isFinished = watch.isFinished
    }
}

extension BrowserModel {
    static let pageWatchCommands = [
        CommandRunner([.watchAdd, .watchList, .watchRemove, .watchCheck]) { model, invocation, source in try await model.runPageWatch(invocation, from: source) },
    ]
}
