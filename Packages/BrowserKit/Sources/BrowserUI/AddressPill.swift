import BrowserCore
import FeatureKit
import SwiftUI

/// The page's host in the sidebar. Clicking it opens the command bar on the current address (like ⌘L).
struct AddressPill: View {
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        let url = model.tabs.selected?.url
        Button { model.openCommandBar(.currentTab) } label: {
            HStack(spacing: 6) {
                if url?.scheme == "https" {
                    Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(.tertiary)
                }
                Text(display(url) ?? String(localized: "Search or enter address"))
                    .foregroundStyle(url == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                ForEach(Array(model.selectedPageBadges.enumerated()), id: \.offset) { _, badge in
                    BadgeLabel(badge: badge)
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .controlGlass(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), fallback: .primary.opacity(hovering ? 0.09 : 0.05))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(url?.absoluteString ?? "")
    }

    private func display(_ url: URL?) -> String? {
        guard let url else { return nil }
        guard let host = url.host else { return url.absoluteString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// A feature's number by the address, like the requests the ad blocker blocked. Quiet: tertiary, small.
private struct BadgeLabel: View {
    let badge: PageBadge

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: badge.symbol).font(.system(size: 10))
            Text(badge.count, format: .number).font(.system(size: 11)).monospacedDigit()
        }
        .foregroundStyle(.tertiary)
        .help(badge.help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badge.help)
    }
}
