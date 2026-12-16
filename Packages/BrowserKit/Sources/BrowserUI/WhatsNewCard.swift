import BrowserCore
import SwiftUI

/// A small card in the corner of the page after an update: a few short lines, a link, a close
/// button. It goes away by itself after a while unless the pointer is on it.
struct WhatsNewCard: View {
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        let items = model.whatsNew
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("What's New in Koru", systemImage: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { model.dismissWhatsNew() } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close")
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
        .padding(12)
        .frame(width: 320, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
        .onHover { hovering = $0 }
        .task(id: items) {
            // Out of the way after 20 seconds, unless you're reading it.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                if !hovering { model.dismissWhatsNew(); return }
            }
        }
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
