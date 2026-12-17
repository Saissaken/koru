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
    let presence: SiteChipPresence
    /// Whether the page in front plays a video full screen, where the chip never shows.
    let isFullScreenVideo: @MainActor () -> Bool

    var body: some View {
        let label = currentLabel
        ZStack {
            if presence.isShown, let label {
                chip(label: label, security: model.selectedConnectionSecurity)
                    .transition(.card(from: .top))
            }
        }
        .padding(4)
        .motion(Motion.standard, value: presence.isShown)
        .onChange(of: label) { old, new in
            show(label: new, previous: old, trigger: .navigation)
        }
        .onChange(of: model.tabs.selectedID) {
            show(label: label, previous: nil, trigger: .tabSwitch)
        }
        // The pill says it once the sidebar is back; a toast takes the same spot.
        .onChange(of: model.settings.isSidebarVisible) { _, visible in
            if visible { presence.hide() }
        }
        .onChange(of: model.toast == nil) { _, noToast in
            if !noToast { presence.hide() }
        }
    }

    /// The site of the page in front, the same address the lock judges.
    private var currentLabel: String? {
        let state = model.tabs.selectedID.flatMap(model.state(of:))
        return SiteChip.label(for: state?.certificateProblemURL ?? state?.url ?? model.tabs.selected?.url)
    }

    private func show(label: String?, previous: String?, trigger: SiteChip.Trigger) {
        let shows = SiteChip.shows(label: label, previous: previous, trigger: trigger,
                                   sidebarVisible: model.settings.isSidebarVisible,
                                   fullScreenVideo: isFullScreenVideo())
        guard shows, model.toast == nil, let label else {
            if trigger == .tabSwitch || label == nil { presence.hide() }
            return
        }
        presence.show()
        let security = model.selectedConnectionSecurity
        let spoken = security.isWarning ? String(localized: "\(label), not secure") : label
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
            .font(.system(size: 12, weight: .medium))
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
    var selectedConnectionSecurity: ConnectionSecurity {
        tabs.selectedID.flatMap(state(of:))?.security
            ?? ConnectionSecurity.evaluate(url: tabs.selected?.url, hasOnlySecureContent: true, certificateProblem: nil)
    }
}
