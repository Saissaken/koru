import AppKit
import BrowserCore
import SwiftUI
import UniformTypeIdentifiers

/// A small card in the page's top corner with recent downloads. Every button runs a `downloads.*` command.
/// It drops in from the top like the other cards, and hides by itself a few seconds after the last
/// download ends, unless the pointer is on it.
struct DownloadsPanel: View {
    let model: BrowserModel

    var body: some View {
        ZStack {
            if model.isShowingDownloads {
                DownloadsCard(model: model)
                    .transition(.card(from: .top))
            }
        }
        // Room for the card's shadow while it moves.
        .padding(4)
        .motion(Motion.standard, value: model.isShowingDownloads)
    }
}

private struct DownloadsCard: View {
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        let items = Array(model.downloads.items.prefix(6))
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Downloads", systemImage: "arrow.down.circle")
                    .font(.body.weight(.semibold))
                Spacer()
                if model.downloads.items.contains(where: { !$0.isActive }) {
                    Button("Clear") { model.perform(CommandInvocation(.downloadsClear)) }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Remove ended downloads from the list. Files stay.")
                }
                Button { hide() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close")
                .accessibilityLabel("Close Downloads")
            }
            if items.isEmpty {
                Text("No downloads yet")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                DownloadRow(item: item, model: model).transition(.row)
            }
        }
        .padding(12)
        .frame(width: 300, alignment: .leading)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous))
        .motion(Motion.standard, value: items.map(\.id))
        .onHover { hovering = $0 }
        // Esc while the panel has the keyboard (after a click in it, or with Full Keyboard Access).
        .onExitCommand { hide() }
        .task(id: model.downloads.active.isEmpty) {
            guard model.downloads.active.isEmpty else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                if !hovering, model.downloads.active.isEmpty { model.showDownloads(false); return }
            }
        }
    }

    private func hide() { model.perform(CommandInvocation(.downloadsHide)) }
}

struct DownloadRow: View {
    let item: Download
    let model: BrowserModel
    @State private var hovering = false
    /// When the row last looked for a stall, so "time left" goes away once bytes stop coming.
    @State private var checkedAt = Date.distantPast

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.fileName)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if item.isActive {
                    if let fraction = item.fraction {
                        ProgressView(value: fraction).controlSize(.small)
                            .motion(Motion.standard, value: fraction)
                    } else {
                        ProgressView().progressViewStyle(.linear).controlSize(.small)
                    }
                }
                Text(status)
                    .font(.caption)
                    .foregroundStyle(item.state == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            Spacer(minLength: 4)
            if item.isActive {
                RowButton(symbol: "xmark.circle.fill", help: "Cancel") { run(.downloadsCancel) }
            } else if item.canResume {
                // A failed download starts again (Retry); a cancelled one goes on where it stopped when it can.
                RowButton(symbol: "arrow.clockwise.circle.fill", help: item.state == .failed ? "Retry" : "Resume") { run(.downloadsResume) }
            } else if item.fileURL != nil {
                RowButton(symbol: "magnifyingglass.circle.fill", help: "Show in Finder") { run(.downloadsReveal) }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background { RowHighlight(isSelected: false, hovering: hovering && item.state == .finished) }
        .contentShape(Rectangle())
        .modifier(FileDrag(file: item.state == .finished ? item.fileURL : nil))
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
        .onTapGesture { if item.state == .finished { run(.downloadsOpen) } }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open")) { if item.state == .finished { run(.downloadsOpen) } }
        // One look, a little after each measure: WebKit says nothing while a download stalls.
        // Not a timer: when nothing changes it runs once and stops.
        .task(id: item.isActive ? model.downloadSpeed.measuredAt(item.id) : nil) {
            guard item.isActive else { return }
            try? await Task.sleep(for: .seconds(DownloadSpeedometer.staleAfter + 0.5))
            if !Task.isCancelled { checkedAt = Date() }
        }
    }

    /// "12 MB of 40 MB · 2 min left" while the size is known, otherwise the list's own status ("3.2 MB", "Failed").
    private var status: String {
        guard item.isActive, let total = item.totalBytes, total > 0 else { return item.localizedStatus }
        let received = item.receivedBytes.formatted(.byteCount(style: .file))
        let sizes = String(localized: "\(received) of \(total.formatted(.byteCount(style: .file)))")
        guard let seconds = model.downloadSpeed.timeLeft(for: item, at: max(checkedAt, Date())) else { return sizes }
        let left = Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
        return String(localized: "\(sizes) · \(left) left", comment: "A running download: its sizes, then the time it has left, like “2 min”.")
    }

    private var icon: NSImage {
        if let file = item.fileURL, FileManager.default.fileExists(atPath: file.path) {
            return NSWorkspace.shared.icon(forFile: file.path)
        }
        let ext = (item.fileName as NSString).pathExtension
        return NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
    }

    private func run(_ id: CommandID) {
        model.perform(CommandInvocation(id, ["id": .string(item.id.uuidString)]))
    }
}

/// A finished file drags out of the panel like one in Finder: to the desktop, a folder, Mail or any app.
private struct FileDrag: ViewModifier {
    let file: URL?

    func body(content: Content) -> some View {
        if let file {
            content.onDrag { NSItemProvider(contentsOf: file) ?? NSItemProvider() }
        } else {
            content
        }
    }
}

private struct RowButton: View {
    let symbol: String
    let help: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(Text(help))
        .accessibilityLabel(Text(help))
    }
}

/// While a file downloads and the panel is closed, a small ring in the sidebar shows how far the
/// downloads are together; a click opens the panel (`downloads.show`). Gone otherwise, so the
/// sidebar keeps no permanent button. It redraws only when progress moves a visible step.
struct DownloadsIndicator: View {
    let model: BrowserModel
    var size = CGSize(width: 26, height: 24)
    @State private var hovering = false

    var body: some View {
        let showing = !model.isShowingDownloads && !model.downloads.active.isEmpty
        ZStack {
            if showing { button.transition(.tile) }
        }
        .motion(Motion.quick, value: showing)
    }

    private var button: some View {
        // 50 steps, like the Dock's bar: about one point of the ring each.
        let step = model.downloads.combinedProgress.map { ($0 * 50).rounded(.down) / 50 } ?? 0
        return Button { model.perform(CommandInvocation(.downloadsShow)) } label: {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 2)
                Circle()
                    .trim(from: 0, to: step)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .motion(Motion.quick, value: step)
                Image(systemName: "arrow.down")
                    .font(.system(size: 10, weight: .bold))
            }
            .frame(width: 16, height: 16)
            .frame(width: size.width, height: size.height)
        }
        .buttonStyle(SidebarButtonStyle(shape: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), hovering: hovering))
        .foregroundStyle(.secondary)
        .help(Text("Show Downloads"))
        .accessibilityLabel(Text("Downloads"))
        .accessibilityValue(Text(step.formatted(.percent.precision(.fractionLength(0)))))
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}

extension Download {
    /// `statusText` in the person's language and number format, for the panel and the command bar.
    /// `downloads.list` keeps the English one for agents.
    var localizedStatus: String {
        switch state {
        case .downloading:
            if let fraction { return Int((fraction * 100).rounded(.down)).formatted(.percent) }
            return receivedBytes.formatted(.byteCount(style: .file))
        case .finished: return (totalBytes ?? receivedBytes).formatted(.byteCount(style: .file))
        case .failed: return error ?? String(localized: "Failed", comment: "A download that failed")
        case .cancelled: return String(localized: "Cancelled", comment: "A download that was cancelled")
        }
    }
}
