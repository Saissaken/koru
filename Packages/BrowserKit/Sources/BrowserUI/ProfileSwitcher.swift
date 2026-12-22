import BrowserCore
import SwiftUI

/// Profile icons at the foot of the sidebar. Hovering one shows its name on a glass label above it
/// (`ProfileNameTip`). Click to switch, ⌃1…⌃9 from the keyboard. "+" asks for a name first. While
/// browsing privately, a "Private" badge takes their place. A tab dragged onto another profile's
/// icon moves there (`tabs.moveToProfile`).
struct ProfileSwitcher: View {
    let model: BrowserModel
    /// Measures the icons, so a tab dragged from the list knows which one it's over.
    var drop: ProfileDrop?
    /// The private profile shows only while the pointer is over the switcher, so it stays out of the way.
    @State private var hovering = false
    @State private var reorder = ReorderState<Profile.ID>()
    @State private var naming = false
    @Environment(\.browserWindow) private var window

    var body: some View {
        if model.content(of: window).isPrivate {
            PrivateBadge(model: model)
        } else {
            profiles
        }
    }

    @ViewBuilder private var profiles: some View {
        let order = model.profiles.profiles.map(\.id)
        let shownID = model.content(of: window).profileID
        // Rows, not one endless row: with six profiles it was wider than the sidebar (`ProfileIconRows`).
        ProfileIconLayout {
            ForEach(Array(model.profiles.profiles.enumerated()), id: \.element.id) { index, profile in
                ProfileButton(
                    profile: profile,
                    keys: model.shortcuts.chords(for: CommandInvocation(.profilesSwitchPosition, ["position": .integer(index + 1)])).first?.symbols,
                    isActive: profile.id == shownID,
                    isAgentProfile: profile.id == model.profiles.agentProfileID,
                    isDropTarget: drop?.target == profile.id
                ) { model.perform(CommandInvocation(.profilesSwitch, ["profile": .string(profile.id.uuidString)])) }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { drop?.icons[profile.id] = $0 }
                .reorderable(profile.id, in: order, state: reorder, space: "profiles") { id, index in
                    model.perform(CommandInvocation(.profilesMove, ["profile": .string(id.uuidString), "index": .integer(index)]))
                }
                .transition(.tile)
            }
            if hovering {
                ProfileButton(symbol: "eye.slash", help: Self.withKeys(String(localized: "Private: nothing is saved, and it's gone when you close it"), model.shortcutSymbols(for: .privateOpen))) {
                    model.perform(CommandInvocation(.privateOpen))
                }
                .transition(.tile)
                .layoutValue(key: ProfileIconRole.self, value: .privateBrowsing)
            }
            newProfileButton
                .layoutValue(key: ProfileIconRole.self, value: .newProfile)
        }
        .coordinateSpace(.named("profiles"))
        .motion(Motion.standard, value: order)
        // No name over an icon being dragged.
        .transformPreference(ProfileNameTipKey.self) { [isDragging = reorder.dragging != nil] tip in
            if isDragging { tip = nil }
        }
        .padding(.vertical, 1)
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(Motion.resolved(Motion.quick)) { hovering = inside } }
    }

    private var newProfileButton: some View {
        ProfileButton(symbol: "plus", help: Self.withKeys(String(localized: "New Profile"), model.shortcutSymbols(for: .profilesNew))) {
            naming = true
        }
        .popover(isPresented: $naming, arrowEdge: .top) {
            NewProfilePopover(placeholder: model.profiles.suggestedName(base: String(localized: "Profile"))) { name in
                naming = false
                var arguments: [String: CommandValue] = [:]
                if let name = ProfileList.cleanedName(name) { arguments["name"] = .string(name) }
                model.perform(CommandInvocation(.profilesNew, arguments))
            } cancel: {
                naming = false
            }
        }
    }

    /// "New Profile (⌥⇧⌘N)": a tooltip and its keys, in one localized string.
    nonisolated static func withKeys(_ help: String, _ keys: String?) -> String {
        guard let keys else { return help }
        return String(localized: "\(help) (\(keys))", comment: "A tooltip followed by its keyboard shortcut")
    }
}

/// Names a profile before it's made: the field has focus, Return creates it (an empty field takes
/// the suggested name), Esc cancels.
private struct NewProfilePopover: View {
    let placeholder: String
    let create: (String) -> Void
    let cancel: () -> Void
    @State private var name = ""
    @State private var done = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("New Profile")
                .font(.headline)
            TextField("Name", text: $name, prompt: Text(placeholder))
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(submit)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Create", action: submit)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 240)
        .onAppear { focused = true }
    }

    /// Return reaches both the field and the default button; only the first one creates.
    private func submit() {
        guard !done else { return }
        done = true
        create(name)
    }
}

/// Says the window is private, with a button to leave it (`private.close`).
private struct PrivateBadge: View {
    let model: BrowserModel
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "eye.slash")
            Text("Private")
            Spacer(minLength: 0)
            Button { model.perform(CommandInvocation(.privateClose)) } label: {
                Text("Close")
                    .padding(.horizontal, 8)
                    .frame(height: 22)
            }
            .buttonStyle(SidebarButtonStyle(shape: Capsule(), hovering: hovering))
            .foregroundStyle(.secondary)
            .onHover { hovering = $0 }
            .help(String(localized: "Close the private window. Its tabs, cookies and site data are discarded."))
        }
        .font(.callout.weight(.semibold))
        .foregroundStyle(Color.indigo)
        .padding(.leading, 8)
        .padding(.trailing, 3)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).fill(Color.indigo.opacity(0.14)))
    }
}

private struct ProfileButton: View {
    let symbol: String
    let help: String
    var isActive = false
    var isAgentProfile = false
    /// A tab dragged from the list is over this icon: letting go moves it to this profile.
    var isDropTarget = false
    /// The profile's color: a dot under inactive icons, a tint on the active one's glass.
    var tint: Color?
    /// A profile's name and keys, for the glass label. The other buttons have a plain tooltip.
    private var tip: (name: String, keys: String?)?
    let action: () -> Void
    @State private var hovering = false
    /// The middle of the icon's top edge in the bottom of the sidebar, where the label points.
    @State private var top = CGPoint.zero

    init(symbol: String, help: String, isActive: Bool = false, action: @escaping () -> Void) {
        self.symbol = symbol
        self.help = help
        self.isActive = isActive
        self.action = action
    }

    init(profile: Profile, keys: String?, isActive: Bool, isAgentProfile: Bool, isDropTarget: Bool = false, action: @escaping () -> Void) {
        let name = profile.name
        let help = isAgentProfile ? String(localized: "\(name) · agents work here", comment: "Tooltip of the profile agents use") : name
        self.init(symbol: profile.symbol, help: ProfileSwitcher.withKeys(help, keys), isActive: isActive, action: action)
        self.isAgentProfile = isAgentProfile
        self.isDropTarget = isDropTarget
        tint = profile.color?.color
        tip = (help, keys)
    }

    var body: some View {
        // A tap, not a Button, so letting go after a drag doesn't switch profile.
        Image(systemName: isActive ? filled(symbol) : symbol)
            .contentTransition(.symbolEffect(.replace))
            .font(.system(size: 13, weight: isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? .primary : .secondary)
            .frame(width: ProfileIconRows.iconWidth, height: ProfileIconRows.iconHeight)
            .modifier(ProfileBackground(isActive: isActive, hovering: hovering || isDropTarget, tint: tint))
            .overlay {
                if isDropTarget {
                    RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .transition(.opacity)
                }
            }
            .scaleEffect(isDropTarget ? 1.12 : 1)
            .motion(Motion.quick, value: isDropTarget)
            .overlay(alignment: .bottom) {
                if let tint, !isActive {
                    Circle().fill(tint).frame(width: 4, height: 4).offset(y: -2)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isAgentProfile && symbol != Profile.agentSymbol {
                    Image(systemName: "sparkle").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.accentColor).offset(x: 1, y: -1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .activatesFromKeyboard(activate: action)
            .modifier(PlainTooltip(text: tip == nil ? help : nil))
            .onHover { hovering = $0 }
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .named(ProfileNameTip.space))
                return CGPoint(x: frame.midX, y: frame.minY)
            } action: { top = $0 }
            .preference(key: ProfileNameTipKey.self, value: hovering ? tip.map { ProfileNameTip(name: $0.name, keys: $0.keys, top: top) } : nil)
            .motion(Motion.quick, value: hovering)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(help)
            .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }

    private func filled(_ symbol: String) -> String {
        symbol == "plus" || symbol == Profile.agentSymbol ? symbol : symbol + ".fill"
    }
}

/// The system's tooltip, or none at all.
private struct PlainTooltip: ViewModifier {
    let text: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let text { content.help(text) } else { content }
    }
}

/// The active profile sits on glass, tinted with its color; the others show a light fill on hover.
private struct ProfileBackground: ViewModifier {
    let isActive: Bool
    let hovering: Bool
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
        if isActive {
            content.controlGlass(in: shape, tint: tint?.opacity(0.35), fallback: (tint ?? .primary).opacity(0.14))
        } else {
            content.background { RowHighlight(isSelected: false, hovering: hovering) }
        }
    }
}
