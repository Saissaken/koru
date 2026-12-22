import BrowserCore
import SwiftUI

/// The tabs ⌃Tab walks, most recent first, with the one picked highlighted. Shown while ⌃ is held.
struct RecentTabsOverlay: View {
    let model: BrowserModel
    /// Rows that fit before the list scrolls with the pick.
    private static let rowLimit = 9

    var body: some View {
        ZStack {
            if model.isRecentSwitchShown, let current = model.recentSwitch {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(current.visibleRange(limit: Self.rowLimit)), id: \.self) { index in
                        if let tab = model.tabs.tab(current.order[index]) {
                            row(tab, isPicked: index == current.index)
                        }
                    }
                }
                .padding(8)
                .frame(width: 340)
                .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
                .transition(.opacity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Recent Tabs"))
            }
        }
        .padding(4)
        .animation(.easeOut(duration: 0.12), value: model.isRecentSwitchShown)
    }

    private func row(_ tab: Tab, isPicked: Bool) -> some View {
        HStack(spacing: 8) {
            // A private window's sites stay off the disk.
            FaviconView(url: tab.url, size: 16, keepsOnDisk: !model.isPrivate)
            Text(tab.displayTitle.isEmpty ? String(localized: "New Tab") : tab.displayTitle)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .font(.body)
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
                .fill(isPicked ? AnyShapeStyle(Color.accentColor.opacity(0.28)) : AnyShapeStyle(Color.clear))
        )
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
