import AppKit
import BrowserCore
import SwiftUI
import WebEngine

struct TabRow: View {
    let tab: Tab
    let state: PageState?
    let isSelected: Bool
    let isFavorite: Bool
    var isAgentTab = false
    let select: () -> Void
    let close: () -> Void
    let toggleFavorite: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            icon.frame(width: 16, height: 16)
            Text(tab.displayTitle.isEmpty ? String(localized: "New Tab") : tab.displayTitle)
                .lineLimit(1)
                .truncationMode(.tail)
                // Sleeping tabs (no live page) are a little quieter.
                .opacity(state == nil && !isSelected ? 0.65 : 1)
            Spacer(minLength: 0)
            if state?.hasWaitingDialog == true && !hovering {
                WaitingDialogDot()
            }
            if isAgentTab && !hovering {
                Image(systemName: "sparkles")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .help("Opened by an agent")
            }
            if hovering || isSelected {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close Tab")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 8)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? AnyShapeStyle(.background.opacity(0.85)) : AnyShapeStyle(.primary.opacity(hovering ? 0.06 : 0)))
                .shadow(color: .black.opacity(isSelected ? 0.08 : 0), radius: 1, y: 0.5)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Copy Link") {
                guard let url = tab.url else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
            .disabled(tab.url == nil)
            Button(isFavorite ? LocalizedStringKey("Remove from Favorites") : LocalizedStringKey("Add to Favorites"), action: toggleFavorite)
                .disabled(tab.url == nil)
            Divider()
            Button("Close Tab", action: close)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var icon: some View {
        if state?.isLoading == true {
            ProgressView().controlSize(.mini)
        } else {
            FaviconView(url: tab.url, size: 16)
        }
    }
}

/// The page of a tab off screen has a message for you. It shows when you open the tab.
struct WaitingDialogDot: View {
    var body: some View {
        Circle()
            .fill(Color.accentColor)
            .frame(width: 7, height: 7)
            .help("This page has a message for you")
            .accessibilityLabel("Has a message")
            .transition(.scale.combined(with: .opacity))
    }
}
