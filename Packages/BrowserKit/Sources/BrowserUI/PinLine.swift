import BrowserCore
import SwiftUI

/// The line between the pinned tabs and the rest, like Arc's. Clean Up at its end
/// closes every tab below it (`tabs.cleanUp`).
struct PinLine: View {
    /// Nil when there's nothing below the line to clean up.
    var cleanUp: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            line
            if let cleanUp {
                Button(action: cleanUp) {
                    Label("Clean Up", systemImage: "arrow.down")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(hovering ? .secondary : .tertiary)
                }
                .buttonStyle(.plain)
                .help("Close every tab below the line. ⌘Z brings them back.")
                .onHover { hovering = $0 }
                .padding(.trailing, 8)
                .transition(.opacity)
            }
        }
        // The same height with and without Clean Up: places below it are worked out, not measured.
        .frame(height: SidebarMetrics.lineHeight)
        .motion(Motion.quick, value: cleanUp == nil)
    }

    private var line: some View {
        Capsule()
            .fill(Color.primary.opacity(0.12))
            .frame(height: 1)
            .padding(.horizontal, 8)
            .accessibilityHidden(true)
    }
}
