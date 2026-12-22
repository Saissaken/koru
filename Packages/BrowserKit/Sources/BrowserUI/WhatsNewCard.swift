import AppKit
import BrowserCore
import SwiftUI

/// A card at the bottom of the sidebar after an update: which build, then its lines by kind,
/// full width so they read easily. It stays until you close it, out of the page's way.
struct WhatsNewCard: View {
    let model: BrowserModel
    @State private var isHovering = false

    var body: some View {
        let items = model.whatsNew
        if !items.isEmpty { card(items) }
    }

    private func card(_ items: [ReleaseNotes.Item]) -> some View {
        let release = model.currentRelease
        let hidden = max(0, model.currentNotes.count - items.count)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("What's New")
                        .font(.body.weight(.semibold))
                    if let release {
                        Text(ReleaseNoteStyle.heading(release, short: true))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
                CloseButton(size: 18) { model.dismissWhatsNew() }
                    .opacity(isHovering ? 1 : 0.6)
            }
            ForEach(Array(ReleaseNotes.grouped(items).enumerated()), id: \.offset) { _, group in
                KindGroup(kind: group.kind, items: group.items, textSize: 12)
            }
            Divider().opacity(0.5)
            Button { model.openReleaseNotes() } label: {
                HStack(spacing: 4) {
                    if hidden > 0 { Text("See \(hidden) More") } else { Text("All Release Notes") }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 10, weight: .semibold))
                }
                .font(.callout.weight(.medium))
                .foregroundStyle(Color.accentColor)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous))
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("All Release Notes") { model.openReleaseNotes() }
            Button("Close") { model.dismissWhatsNew() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("What's New")
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// One kind's lines: a small colored label (symbol and word), then each line in full width.
struct KindGroup: View {
    let kind: ReleaseNotes.Item.Kind?
    let items: [ReleaseNotes.Item]
    let textSize: CGFloat

    /// Text styles nearest to `textSize` (13: body, 12: callout), so the lines follow the system's.
    private var itemFont: Font { textSize >= 13 ? .body : .callout }
    private var headerFont: Font { (textSize >= 13 ? Font.subheadline : .caption).weight(.semibold) }

    var body: some View {
        let style = ReleaseNoteStyle(kind)
        VStack(alignment: .leading, spacing: textSize * 0.4) {
            Label {
                Text(style.label)
            } icon: {
                Image(systemName: style.symbol)
                    .symbolRenderingMode(.hierarchical)
            }
            .labelStyle(CompactLabelStyle())
            .font(headerFont)
            .foregroundStyle(style.color)
            .textCase(.uppercase)
            .kerning(0.4)
            .accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Text(item.text)
                    .font(itemFont)
                    .foregroundStyle(.primary.opacity(0.88))
                    .lineSpacing(textSize * 0.18)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }
}

/// Symbol and word side by side, close together, so the label stays narrow.
private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

/// How each kind of line looks, in the card and in the full view.
struct ReleaseNoteStyle {
    let label: LocalizedStringKey
    let symbol: String
    let color: Color

    init(_ kind: ReleaseNotes.Item.Kind?) {
        switch kind {
        case .new:
            label = "New"
            symbol = "sparkle"
            color = .accentColor
        case .improved:
            label = "Improved"
            symbol = "wand.and.stars"
            color = .purple
        case .fixed:
            label = "Fixed"
            symbol = "ladybug.fill"
            color = .orange
        case nil:
            label = "Also"
            symbol = "circle.grid.2x2.fill"
            color = .secondary
        }
    }

    /// "Koru 31 · Dec 16, 2026", or "Koru 31 · Dec 16" when short. Without a date, just "Koru 31".
    static func heading(_ section: ReleaseNotes.Section, short: Bool) -> String {
        let name = String(localized: "Koru \(section.title)")
        guard let day = date(section.date) else { return name }
        let format: Date.FormatStyle = short ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year()
        return name + " · " + day.formatted(format)
    }

    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        // Noon UTC, so the day is the same in every time zone people read it in.
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}

/// A small round close button, like the ones on macOS notifications.
struct CloseButton: View {
    var size: CGFloat = 20
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: max(10, size * 0.45), weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
                .background(Circle().fill(.primary.opacity(0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Close")
        .accessibilityLabel("Close")
    }
}
