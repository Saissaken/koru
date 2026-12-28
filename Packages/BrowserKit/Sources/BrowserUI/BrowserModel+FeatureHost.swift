import BrowserCore
import FeatureKit
import Foundation
import WebEngine
import WebKit

/// What features may ask of the browser.
extension BrowserModel: FeatureHost {
    public func isEnabled(featureID: String) -> Bool {
        features.first { $0.id == featureID }.map { isEnabled($0) } ?? false
    }

    /// Nil while private, so features never remember a private page's site. For an agent's
    /// command, the agent's own tab: never the user's (AGT3-2).
    public var currentURL: URL? {
        if CommandCaller.agent != nil { return commandPageURL }
        return isPrivate ? nil : tabs.selected?.url
    }

    public func reloadCurrentPage() { featureCommandPage?.reload() }

    /// The page "current page" means for a feature: the one on screen, or for an agent's command
    /// the agent's own tab, so an agent never reads or changes the user's page through a feature
    /// (AGT4-3). Nil when the agent has no tab, or its tab sleeps.
    private var featureCommandPage: PageController? {
        guard let agentID = CommandCaller.agent else { return selectedPage }
        return agents.activity.focus(for: agentID).flatMap { agentSession.awakePage($0) }
    }

    /// The tab of `featureCommandPage`.
    private var featureCommandTab: Tab.ID? {
        guard let agentID = CommandCaller.agent else { return tabs.selectedID }
        return agents.activity.focus(for: agentID)
    }

    public func reinstallFeatures() { applyFeatures() }

    public func evaluateInCurrentPage(_ functionBody: String, in world: WKContentWorld) async throws -> String? {
        guard let page = featureCommandPage else { throw CommandError.unavailable("No page is open.") }
        return try await page.runScript(functionBody, in: world)
    }

    public func setBadge(_ badge: PageBadge?, featureID: String, for webView: WKWebView) {
        guard let tab = profileStore.sessions.values.lazy.compactMap({ $0.tabID(of: webView) }).first,
              pageBadges[tab]?[featureID] != badge else { return }
        var badges = pageBadges[tab] ?? [:]
        badges[featureID] = badge
        pageBadges[tab] = badges.isEmpty ? nil : badges
    }

    public func pageBadge(featureID: String) -> PageBadge? {
        featureCommandTab.flatMap { pageBadges[$0]?[featureID] }
    }

    /// The badges of the tab the user is looking at, in a stable order.
    public var selectedPageBadges: [PageBadge] {
        guard let id = tabs.selectedID, let badges = pageBadges[id] else { return [] }
        return badges.sorted { $0.key < $1.key }.map(\.value)
    }

    public func runInCurrentPage(_ script: String, in world: WKContentWorld) async -> String? {
        await featureCommandPage?.pageValue(script, in: world)
    }

    public func runInEveryPage(_ script: String, in world: WKContentWorld) {
        for page in profileStore.sessions.values.flatMap(\.awakePages) {
            Task { _ = await page.pageValue(script, in: world) }
        }
    }

    public func storageDirectory(featureID: String) -> URL {
        Self.featureFolder(featureID, in: directory)
    }

    public func storageDirectory(featureID: String, profileID: Profile.ID) -> URL {
        let base = profiles.profile(profileID) != nil ? profileStore.folder(of: profileID) : Self.privateStorage(for: profileID)
        return Self.featureFolder(featureID, in: base)
    }

    /// Where a private window's features keep files while it's open (`closePrivate` removes it).
    static func privateStorage(for profileID: Profile.ID) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("koru-private-\(profileID.uuidString)", isDirectory: true)
    }

    private static func featureFolder(_ featureID: String, in base: URL) -> URL {
        let url = base.appendingPathComponent("Features", isDirectory: true).appendingPathComponent(featureID, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public var activeProfileID: Profile.ID { profiles.activeID }

    public func pages(in profileID: Profile.ID) -> [FeaturePage] {
        guard let session = profileStore.sessions[profileID] else { return [] }
        let selected = session.tabs.selectedID
        return session.tabs.tabs.map { tab in
            FeaturePage(id: tab.id, url: tab.url, title: tab.displayTitle(live: session.pageModels[tab.id]?.state.title), isSelected: tab.id == selected,
                        isLoading: session.pageModels[tab.id]?.state.isLoading ?? false, webView: session.awakePage(tab.id)?.webView)
        }
    }

    @discardableResult
    public func openTab(_ url: URL, in profileID: Profile.ID, selected: Bool) -> FeaturePage? {
        guard profiles.profile(profileID) != nil else { return nil }
        let session = self.session(for: profileID)
        let id: Tab.ID
        if selected {
            if profileID != profiles.activeID { switchProfile(to: profileID) }
            id = session.editTabs { $0.open(Tab(url: url), after: $0.selectedID) }
        } else {
            id = session.openInBackground(url, after: session.tabs.selectedID)
        }
        _ = session.page(for: id)
        return pages(in: profileID).first { $0.id == id }
    }

    public func selectTab(_ id: Tab.ID) {
        guard let held = sessionHolding(id) else { return }
        if held.profileID != profiles.activeID { switchProfile(to: held.profileID) }
        held.session.editTabs { $0.select(id) }
    }

    public func closeTab(_ id: Tab.ID) {
        guard let session = sessionHolding(id)?.session, !session.leavePinned(id) else { return }
        session.close(id)
    }

    public func load(_ url: URL, inTab id: Tab.ID) { sessionHolding(id)?.session.load(url, in: id) }

    public func wake(_ id: Tab.ID) -> WKWebView? { sessionHolding(id)?.session.page(for: id).webView }

    public func remakePages(in profileID: Profile.ID, where needsRemaking: (WKWebView) -> Bool) async {
        await profileStore.sessions[profileID]?.remakePages(where: needsRemaking)
    }

    private func sessionHolding(_ tab: Tab.ID) -> (profileID: Profile.ID, session: ProfileSession)? {
        profileStore.sessions.first { $0.value.tabs.tab(tab) != nil }.map { ($0.key, $0.value) }
    }

    /// Lets features configure the profile's new pages and follow its tabs.
    func connectFeatures(_ session: ProfileSession) {
        let profileID = session.profileID
        session.configurePage = { [weak self] configuration in
            guard let self else { return }
            for feature in features where isEnabled(feature) { feature.configure(configuration, profileID: profileID) }
        }
        session.onPagesChange = { [weak self] in self?.notePagesChanged(in: profileID) }
    }

    /// Tells features once per turn of the run loop, however many changes came.
    private func notePagesChanged(in profileID: Profile.ID) {
        let first = pendingPageChanges.isEmpty
        pendingPageChanges.insert(profileID)
        guard first else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let changed = pendingPageChanges
            pendingPageChanges = []
            FlowTrace.hibernation.measure("features told") {
                for id in changed {
                    for feature in features where isEnabled(feature) { feature.pagesDidChange(in: id) }
                }
            }
        }
    }
}
