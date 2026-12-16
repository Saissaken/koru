import BrowserCore
import SwiftUI

/// The page's host in the sidebar. Clicking it opens the command bar on the current address (like ⌘L).
struct AddressPill: View {
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        let url = model.tabs.selected?.url
        Button { model.openCommandBar(.currentTab) } label: {
            HStack(spacing: 6) {
                if url?.scheme == "https" {
                    Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(.tertiary)
                }
                Text(display(url) ?? String(localized: "Search or enter address"))
                    .foregroundStyle(url == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .controlGlass(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), fallback: .primary.opacity(hovering ? 0.09 : 0.05))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(url?.absoluteString ?? "")
    }

    private func display(_ url: URL?) -> String? {
        guard let url else { return nil }
        guard let host = url.host else { return url.absoluteString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
