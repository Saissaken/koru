import BrowserCore
import SwiftUI

/// A quiet line above the profiles once an update is downloaded. Koru never restarts on its own:
/// click to restart now, or the update installs when you quit.
struct UpdateReadyBar: View {
    let model: BrowserModel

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
            .buttonStyle(.plain)
            .help("Koru installs the update when you quit. Click to restart now.")
            .transition(.card(from: .bottom))
        }
    }
}
