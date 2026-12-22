import BrowserCore
import SwiftUI

struct ProfileSettingsRow: View {
    let model: BrowserModel
    let profile: Profile
    @State private var name = ""

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Profile.symbols, id: \.self) { symbol in
                    Button {
                        model.perform(CommandInvocation(.profilesSetSymbol, ["symbol": .string(symbol), "profile": .string(profile.id.uuidString)]))
                    } label: { Image(systemName: symbol) }
                }
            } label: {
                Image(systemName: profile.symbol)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel(Text("Profile Icon"))
            .help("Profile Icon")
            ProfileColorMenu(model: model, profile: profile)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .onSubmit { commitName() }
            RemoveRowButton(title: String(localized: "Delete \(profile.name)")) {
                // Asks first (`CommandConfirmation`), then runs `profiles.delete`.
                model.confirmThenPerform(CommandInvocation(.profilesDelete, ["profile": .string(profile.id.uuidString)]))
            }
            .disabled(model.profiles.profiles.count < 2)
        }
        .onAppear { name = profile.name }
        .onDisappear { commitName() }
    }

    /// Runs `profiles.rename`. An empty name keeps the old one.
    private func commitName() {
        guard let cleaned = ProfileList.cleanedName(name) else { name = profile.name; return }
        name = cleaned
        if cleaned != profile.name {
            model.perform(CommandInvocation(.profilesRename, ["profile": .string(profile.id.uuidString), "name": .string(cleaned)]))
        }
    }
}

/// Picks the color a profile tints the sidebar with (`profiles.setColor`).
private struct ProfileColorMenu: View {
    let model: BrowserModel
    let profile: Profile

    var body: some View {
        Menu {
            Button("No Color") { set("none") }
            Divider()
            ForEach(ProfileColor.allCases, id: \.self) { color in
                Button { set(color.rawValue) } label: {
                    Label { Text(color.displayName) } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(color.color)
                    }
                }
            }
        } label: {
            Image(systemName: profile.color == nil ? "circle.dashed" : "circle.fill")
                .foregroundStyle(profile.color?.color ?? .secondary)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel(Text("Profile Color"))
        .accessibilityValue(Text(profile.color?.displayName ?? String(localized: "No Color")))
        .help("Profile Color")
    }

    private func set(_ color: String) {
        model.perform(CommandInvocation(.profilesSetColor, ["color": .string(color), "profile": .string(profile.id.uuidString)]))
    }
}
