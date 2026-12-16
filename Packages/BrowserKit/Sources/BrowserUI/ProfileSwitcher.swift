import BrowserCore
import SwiftUI

/// Profile icons at the foot of the sidebar. Click to switch, ⌃1…⌃9 from the keyboard.
struct ProfileSwitcher: View {
    let model: BrowserModel

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.profiles.profiles.enumerated()), id: \.element.id) { index, profile in
                ProfileButton(
                    profile: profile,
                    shortcut: index < 9 ? index + 1 : nil,
                    isActive: profile.id == model.profiles.activeID
                ) { model.switchProfile(to: profile.id) }
            }
            Spacer(minLength: 0)
            ProfileButton(symbol: "plus", help: String(localized: "New Profile")) { model.addProfile() }
        }
        .frame(height: 30)
    }
}

private struct ProfileButton: View {
    let symbol: String
    let help: String
    var isActive = false
    let action: () -> Void
    @State private var hovering = false

    init(symbol: String, help: String, isActive: Bool = false, action: @escaping () -> Void) {
        self.symbol = symbol
        self.help = help
        self.isActive = isActive
        self.action = action
    }

    init(profile: Profile, shortcut: Int?, isActive: Bool, action: @escaping () -> Void) {
        let suffix = shortcut.map { " (⌃\($0))" } ?? ""
        self.init(symbol: profile.symbol, help: profile.name + suffix, isActive: isActive, action: action)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: isActive ? filled(symbol) : symbol)
                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? .primary : .secondary)
                .frame(width: 28, height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.primary.opacity(isActive ? 0.1 : (hovering ? 0.06 : 0))))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
        .accessibilityLabel(help)
    }

    private func filled(_ symbol: String) -> String {
        symbol == "plus" ? symbol : symbol + ".fill"
    }
}
