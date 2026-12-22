import BrowserCore
import SwiftUI
import WebEngine

/// The Archive at the bottom of the sidebar: tabs that closed themselves after going unused.
/// Closed until clicked; a click on a tab opens it again where it was.
struct ArchiveSection: View {
    let model: BrowserModel
    @State private var isOpen = false
    @State private var hovering = false
    @Environment(\.browserWindow) private var window

    /// Rows shown when open; the rest are a ⌘T away.
    private static let shownCount = 8

    var body: some View {
        let shown = model.content(of: window)
        let archived = shown.archivedTabs
        if !archived.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                header(count: archived.count)
                if isOpen {
                    ForEach(archived.prefix(Self.shownCount)) { tab in
                        ArchivedTabRow(tab: tab, isPrivate: shown.isPrivate) {
                            model.perform(CommandInvocation(.tabsRestoreArchived, ["id": .string(tab.id.uuidString)]))
                        }
                        .transition(.row)
                    }
                    if archived.count > Self.shownCount {
                        Button("Show All") { model.perform(CommandInvocation(.tabsRestoreArchived)) }
                            .buttonStyle(.plain)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .frame(height: 26)
                    }
                }
            }
            .motion(Motion.standard, value: isOpen)
            .motion(Motion.standard, value: archived.map(\.id))
        }
    }

    private func header(count: Int) -> some View {
        Button { isOpen.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: "archivebox").frame(width: 16)
                Text("Archive")
                Spacer()
                Text(count, format: .number).monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background { RowHighlight(isSelected: false, hovering: hovering) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Archive, \(count) tabs"))
        .accessibilityValue(isOpen ? Text("Expanded") : Text("Collapsed"))
        .help(Text("Tabs you haven't used for a while. Find them in \(model.commandBarKeys) too."))
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}

/// One archived tab: its icon and title. A click opens it again.
private struct ArchivedTabRow: View {
    let tab: Tab
    let isPrivate: Bool
    let restore: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: restore) {
            HStack(spacing: 8) {
                FaviconView(url: tab.url, size: 16, keepsOnDisk: !isPrivate)
                Text(tab.displayTitle.isEmpty ? String(localized: "Untitled") : tab.displayTitle)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .font(.body)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background { RowHighlight(isSelected: false, hovering: hovering) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.displayTitle))
        .accessibilityHint(Text("Opens the tab again"))
        .help(tab.url.map(AddressInput.display) ?? tab.displayTitle)
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}
