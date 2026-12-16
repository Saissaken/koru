import BrowserCore
import SwiftUI

/// A card at the bottom of the sidebar after an update: a few short lines, a link, a close
/// button. It stays until you close it, out of the page's way.
struct WhatsNewCard: View {
    let model: BrowserModel

    var body: some View {
        let items = model.whatsNew
        if !items.isEmpty { card(items) }
    }

    private func card(_ items: [ReleaseNotes.Item]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("What's New in Koru", systemImage: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button { model.dismissWhatsNew() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close")
                .accessibilityLabel("Close What's New")
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(badge(item.kind))
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(color(item.kind).opacity(0.18)))
                        .foregroundStyle(color(item.kind))
                    Text(item.text)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let url = model.releaseURL {
                Button("See the full release") {
                    model.openInNewTab(url)
                    model.dismissWhatsNew()
                }
                .buttonStyle(.link)
                .font(.system(size: 12))
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func badge(_ kind: ReleaseNotes.Item.Kind?) -> String {
        switch kind {
        case .new: String(localized: "NEW")
        case .improved: String(localized: "BETTER")
        case .fixed: String(localized: "FIXED")
        case nil: "•"
        }
    }

    private func color(_ kind: ReleaseNotes.Item.Kind?) -> Color {
        switch kind {
        case .new: .accentColor
        case .improved: .purple
        case .fixed: .green
        case nil: .secondary
        }
    }
}
