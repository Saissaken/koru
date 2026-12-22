import AppKit
import BrowserCore
import SwiftUI
import WebEngine

/// Whether the site chip is on screen, and the one task that will fade it. Nothing runs while it's
/// away: the task sleeps once for `SiteChip.shownFor` and ends.
@MainActor
@Observable
final class SiteChipPresence {
    private(set) var isShown = false
    @ObservationIgnored private var hideTask: Task<Void, Never>?

    /// Shows the chip, or keeps it longer if it's already showing.
    func show() {
        isShown = true
        hideTask?.cancel()
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: SiteChip.shownFor)
            guard !Task.isCancelled else { return }
            self?.isShown = false
            self?.hideTask = nil
        }
    }

    func hide() {
        hideTask?.cancel()
        hideTask = nil
        isShown = false
    }
}

/// With the sidebar hidden, the site and its lock at the page's top edge for a moment after the
/// page moves to another site or another tab comes to the front (`SiteChip`). Clicking it shows
/// the site's information (`site.info`), as the lock in the address pill does.
struct SiteChipView: View {
    let model: BrowserModel
    /// The window the chip is in: it shows that window's page (AR-08).
    let window: WindowState
    let presence: SiteChipPresence
    /// Whether the page in front plays a video full screen, where the chip never shows.
    let isFullScreenVideo: @MainActor () -> Bool

    /// The tab in front and its site: one value, so a tab switch to another site shows the chip once.
    private struct Front: Equatable {
        var tab: Tab.ID?
        var site: SiteChip.Site?
    }

    var body: some View {
        let security = model.connectionSecurity(in: window)
        let front = Front(tab: shown.tabs.selectedID, site: SiteChip.site(for: currentURL, security: security))
        ZStack {
            if presence.isShown, let site = front.site {
                chip(label: site.label, security: security)
                    .transition(.card(from: .top))
            }
        }
        .padding(4)
        .motion(Motion.standard, value: presence.isShown)
        .onChange(of: front) { old, new in
            show(new.site, previous: old.site, trigger: old.tab == new.tab ? .navigation : .tabSwitch, security: security)
        }
        // The pill says it once the sidebar is back; a toast takes the same spot.
        .onChange(of: model.settings.isSidebarVisible) { _, visible in
            if visible { presence.hide() }
        }
        .onChange(of: model.toast == nil) { _, noToast in
            if !noToast { presence.hide() }
        }
    }

    /// The address of the page in front, the same one the lock judges.
    private var currentURL: URL? {
        let shown = self.shown
        let state = shown.tabs.selectedID.flatMap(shown.state(of:))
        return state?.certificateProblemURL ?? state?.url ?? shown.tabs.selected?.url
    }

    private var shown: WindowContent { model.content(of: window) }

    private func show(_ site: SiteChip.Site?, previous: SiteChip.Site?, trigger: SiteChip.Trigger, security: ConnectionSecurity) {
        let shows = SiteChip.shows(site: site, previous: previous, trigger: trigger,
                                   sidebarVisible: model.settings.isSidebarVisible,
                                   fullScreenVideo: isFullScreenVideo())
        guard shows, model.toast == nil, let site else {
            if trigger == .tabSwitch || site == nil { presence.hide() }
            return
        }
        presence.show()
        let spoken = site.isWarning ? String(localized: "\(site.label), not secure") : site.label
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    private func chip(label: String, security: ConnectionSecurity) -> some View {
        Button {
            model.perform(CommandInvocation(.siteInfo))
        } label: {
            HStack(spacing: 5) {
                Image(systemName: security.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(security.tint)
                Text(verbatim: label)
                    .lineLimit(1)
                    // As in the address pill: the end of a host is the part a site can't choose.
                    .truncationMode(.head)
            }
            .font(.callout.weight(.medium))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .frame(maxWidth: 320)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .floatingGlass(in: Capsule(), interactive: true)
        .help(Text("Site Information"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label) + Text(verbatim: ", ") + Text(security.title))
        .accessibilityAddTraits(.isButton)
    }
}

/// The chip's host: clicks go through to the page unless the chip is showing.
final class SiteChipHostingView: NSHostingView<SiteChipView> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        rootView.presence.isShown ? super.hitTest(point) : nil
    }
}

extension BrowserModel {
    /// How safe the connection to the page in front is: the lock in the address pill and the site chip.
    var selectedConnectionSecurity: ConnectionSecurity { connectionSecurity(in: nil) }

    /// The same for the page on screen in `window`. Nil: the front window.
    func connectionSecurity(in window: WindowState?) -> ConnectionSecurity {
        let shown = content(of: window)
        return shown.tabs.selectedID.flatMap(shown.state(of:))?.security
            ?? ConnectionSecurity.evaluate(url: shown.tabs.selected?.url, hasOnlySecureContent: true, certificateProblem: nil)
    }
}
