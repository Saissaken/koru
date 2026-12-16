import BrowserCore
import SwiftUI

/// A quiet line above the profiles once an update is downloaded. Koru never restarts on its own:
/// click to restart now, or the update installs when you quit.
struct UpdateReadyBar: View {
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        if let version = model.updateReady {
            Button {
                model.perform(CommandInvocation(.updatesRestart))
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("Restart to Update")
                        .foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    Text(version)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .font(.system(size: 12))
                .padding(.horizontal, 8)
                .frame(height: 28)
                .controlGlass(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), fallback: .primary.opacity(0.06))
                .contentShape(Rectangle())
            }
            .buttonStyle(UpdateBarButtonStyle(hovering: hovering))
            .onHover { hovering = $0 }
            .help("Koru installs the update when you quit. Click to restart now.")
            .transition(.card(from: .bottom))
        }
    }
}

/// Before macOS 26 the bar has no interactive glass: the row highlight answers the pointer, and
/// a second layer of it answers the click.
private struct UpdateBarButtonStyle: ButtonStyle {
    let hovering: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if !CornerRadius.isGlassAvailable {
                    ZStack {
                        RowHighlight(isSelected: false, hovering: hovering || configuration.isPressed)
                        RowHighlight(isSelected: false, hovering: configuration.isPressed)
                    }
                }
            }
            .motion(Motion.quick, value: hovering)
            .motion(Motion.quick, value: configuration.isPressed)
    }
}
