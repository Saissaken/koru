import AppKit
import BrowserCore
import SwiftUI

/// Every build's notes in a glass panel over the window, newest first. Esc, the close button or
/// a click outside closes it.
struct ReleaseNotesOverlay: View {
    let model: BrowserModel

    var body: some View {
        if model.isReleaseNotesShown {
            ZStack {
                Color.black.opacity(0.16)
                    .contentShape(Rectangle())
                    .onTapGesture { model.isReleaseNotesShown = false }
                ReleaseNotesView(model: model)
                    .padding(40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
        }
    }
}

struct ReleaseNotesView: View {
    let model: BrowserModel

    var body: some View {
        let releases = model.releaseNotes.releases
        VStack(spacing: 0) {
            header
            Divider().opacity(0.5)
            if releases.isEmpty {
                Text("No release notes in this build.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(releases.enumerated()), id: \.offset) { index, release in
                            ReleaseSection(release: release, isCurrent: release.title == model.version)
                            if index < releases.count - 1 {
                                Divider().opacity(0.5).padding(.vertical, 18)
                            }
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 22)
                }
                .scrollIndicators(.automatic)
            }
        }
        .frame(width: 540)
        .frame(maxHeight: 660)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Release Notes")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Release Notes")
                    .font(.system(size: 17, weight: .semibold))
                Text("You're on Koru \(model.version)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            if let url = model.releaseURL {
                Button("View on GitHub") {
                    model.openInNewTab(url)
                    model.isReleaseNotesShown = false
                }
                .buttonStyle(.link)
                .font(.system(size: 12))
            }
            CloseButton(size: 22) { model.isReleaseNotesShown = false }
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }
}

/// One build: its number and date, then its lines by kind.
private struct ReleaseSection: View {
    let release: ReleaseNotes.Section
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Koru \(release.title)")
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                if isCurrent {
                    Text("Installed")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .foregroundStyle(Color.accentColor)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                }
                Spacer(minLength: 0)
                if let day = ReleaseNoteStyle.date(release.date) {
                    Text(day, format: .dateTime.month(.abbreviated).day().year())
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(Array(release.groups.enumerated()), id: \.offset) { _, group in
                KindGroup(kind: group.kind, items: group.items, textSize: 13)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
