import BrowserCore
import SwiftUI

/// Profile icons at the foot of the sidebar. Click to switch, ⌃1…⌃9 from the keyboard.
struct ProfileSwitcher: View {
    let model: BrowserModel
    @State private var reorder = ReorderState<Profile.ID>()

    var body: some View {
        let order = model.profiles.profiles.map(\.id)
        HStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(Array(model.profiles.profiles.enumerated()), id: \.element.id) { index, profile in
                    ProfileButton(
                        profile: profile,
                        keys: model.shortcuts.chords(for: CommandInvocation(.profilesSwitchPosition, ["position": .integer(index + 1)])).first?.symbols,
                        isActive: profile.id == model.profiles.activeID,
                        isAgentProfile: profile.id == model.profiles.agentProfileID
                    ) { model.switchProfile(to: profile.id) }
                    .reorderable(profile.id, in: order, state: reorder, space: "profiles") { id, index in
                        model.moveProfile(id, to: index)
                    }
                    .transition(.tile)
                }
            }
            .coordinateSpace(.named("profiles"))
            .motion(Motion.standard, value: order)
            // The glass moves to the profile you picked.
            .motion(Motion.quick, value: model.profiles.activeID)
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
    var isAgentProfile = false
    let action: () -> Void
    @State private var hovering = false

    init(symbol: String, help: String, isActive: Bool = false, action: @escaping () -> Void) {
        self.symbol = symbol
        self.help = help
        self.isActive = isActive
        self.action = action
    }

    init(profile: Profile, keys: String?, isActive: Bool, isAgentProfile: Bool, action: @escaping () -> Void) {
        let suffix = keys.map { " (\($0))" } ?? ""
        let role = isAgentProfile ? String(localized: " · agents work here") : ""
        self.init(symbol: profile.symbol, help: profile.name + role + suffix, isActive: isActive, action: action)
        self.isAgentProfile = isAgentProfile
    }

    var body: some View {
        // A tap, not a Button, so letting go after a drag doesn't switch profile.
        Image(systemName: isActive ? filled(symbol) : symbol)
            .contentTransition(.symbolEffect(.replace))
            .font(.system(size: 13, weight: isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? .primary : .secondary)
            .frame(width: 28, height: 26)
            .modifier(ProfileBackground(isActive: isActive, hovering: hovering))
            .overlay(alignment: .topTrailing) {
                if isAgentProfile && symbol != Profile.agentSymbol {
                    Image(systemName: "sparkle").font(.system(size: 7, weight: .bold)).foregroundStyle(Color.accentColor).offset(x: -2, y: 2)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .help(help)
            .onHover { hovering = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(help)
            .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }

    private func filled(_ symbol: String) -> String {
        symbol == "plus" || symbol == Profile.agentSymbol ? symbol : symbol + ".fill"
    }
}

/// The active profile sits on glass; the others show a light fill on hover.
private struct ProfileBackground: ViewModifier {
    let isActive: Bool
    let hovering: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
        if isActive {
            content.controlGlass(in: shape, fallback: .primary.opacity(0.1))
        } else {
            content.background(shape.fill(.primary.opacity(hovering ? 0.06 : 0)))
        }
    }
}
