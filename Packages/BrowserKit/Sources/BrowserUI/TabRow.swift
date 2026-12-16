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
    /// Shared by the rows so the selection slides from the old tab to the new one.
    var selection: Namespace.ID?
    var isPrivate = false
    let select: () -> Void
    let close: () -> Void
    let toggleFavorite: () -> Void
    /// The speaker's action: mutes or unmutes the tab (`tabs.mute`).
    var toggleMute: () -> Void = {}
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            icon.frame(width: 16, height: 16).motion(Motion.quick, value: state?.isLoading == true)
            Text(title)
                .lineLimit(1)
                .truncationMode(.tail)
                // Sleeping tabs (no live page) are a little quieter.
                .opacity(state == nil && !isSelected ? 0.65 : 1)
            Spacer(minLength: 0)
            if isMuted || state?.isPlayingSound == true { speaker }
            if isAgentTab && !hovering {
                Image(systemName: "sparkles")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .help("Opened by an agent")
                    .accessibilityHidden(true)
                    .transition(.opacity)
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
                .accessibilityLabel("Close Tab")
                .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 8)
        .frame(height: 32)
        .background { highlight }
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
        .contextMenu {
            Button("Copy Link") {
                guard let url = tab.url else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
            .disabled(tab.url == nil)
            Button(isFavorite ? LocalizedStringKey("Remove from Favorites") : LocalizedStringKey("Add to Favorites"), action: toggleFavorite)
                .disabled(tab.url == nil)
            Button(isMuted ? LocalizedStringKey("Unmute Tab") : LocalizedStringKey("Mute Tab"), action: toggleMute)
            Divider()
            Button("Close Tab", action: close)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilityState)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, select)
        .accessibilityAction(named: Text("Close Tab"), close)
        .accessibilityAction(named: isMuted ? Text("Unmute Tab") : Text("Mute Tab"), toggleMute)
        .accessibilityAction(named: isFavorite ? Text("Remove from Favorites") : Text("Add to Favorites"), toggleFavorite)
    }

    private var isMuted: Bool { state?.isMuted == true }

    /// Shows the tab plays sound, or was muted; a click mutes or unmutes it.
    private var speaker: some View {
        Button(action: toggleMute) {
            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 11))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(isMuted ? "Unmute Tab" : "Mute Tab")
        .accessibilityLabel(isMuted ? "Unmute Tab" : "Mute Tab")
        .transition(.opacity)
    }

    private var title: String { tab.displayTitle.isEmpty ? String(localized: "New Tab") : tab.displayTitle }

    /// The selected tab's fill moves between rows instead of jumping, like a segmented control.
    @ViewBuilder private var highlight: some View {
        if isSelected, let selection {
            RowHighlight(isSelected: true).matchedGeometryEffect(id: "selectedTab", in: selection)
        } else {
            RowHighlight(isSelected: isSelected, hovering: hovering)
        }
    }

    /// What the eye sees but VoiceOver wouldn't: loading, asleep, opened by an agent.
    private var accessibilityState: String {
        var parts: [String] = []
        if state?.isLoading == true { parts.append(String(localized: "Loading")) }
        if state == nil { parts.append(String(localized: "Asleep")) }
        if isAgentTab { parts.append(String(localized: "Opened by an agent")) }
        if isMuted {
            parts.append(String(localized: "Muted"))
        } else if state?.isPlayingSound == true {
            parts.append(String(localized: "Playing sound"))
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder private var icon: some View {
        if state?.isLoading == true {
            ProgressView().controlSize(.mini).transition(.opacity)
        } else {
            FaviconView(url: tab.url, size: 16, keepsOnDisk: !isPrivate).transition(.opacity)
        }
    }
}
