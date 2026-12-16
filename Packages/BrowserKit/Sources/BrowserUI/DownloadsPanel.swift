import AppKit
import BrowserCore
import SwiftUI
import UniformTypeIdentifiers

/// A small card in the page's top corner with recent downloads. Every button runs a `downloads.*` command.
/// It hides by itself a few seconds after the last download ends, unless the pointer is on it.
struct DownloadsPanel: View {
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        let items = Array(model.downloads.items.prefix(6))
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Downloads", systemImage: "arrow.down.circle")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if model.downloads.items.contains(where: { !$0.isActive }) {
                    Button("Clear") { model.perform(CommandInvocation(.downloadsClear)) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .help("Remove ended downloads from the list. Files stay.")
                }
                Button { model.showDownloads(false) } label: {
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
                    .font(.system(size: 12))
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
        .task(id: model.downloads.active.isEmpty) {
            guard model.downloads.active.isEmpty else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                if !hovering, model.downloads.active.isEmpty { model.showDownloads(false); return }
            }
        }
    }
}

private struct DownloadRow: View {
    let item: Download
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.fileName)
                    .font(.system(size: 12))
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
                Text(item.statusText)
                    .font(.system(size: 10))
                    .foregroundStyle(item.state == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            Spacer(minLength: 4)
            if item.isActive {
                RowButton(symbol: "xmark.circle.fill", help: "Cancel") { run(.downloadsCancel) }
            } else if item.canResume {
                RowButton(symbol: "arrow.clockwise.circle.fill", help: "Resume") { run(.downloadsResume) }
            } else if item.fileURL != nil {
                RowButton(symbol: "magnifyingglass.circle.fill", help: "Show in Finder") { run(.downloadsReveal) }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background { RowHighlight(isSelected: false, hovering: hovering && item.state == .finished) }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
        .onTapGesture { if item.state == .finished { run(.downloadsOpen) } }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open")) { if item.state == .finished { run(.downloadsOpen) } }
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
