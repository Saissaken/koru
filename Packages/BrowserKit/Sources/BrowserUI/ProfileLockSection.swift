import BrowserCore
import SwiftUI

/// Settings › Privacy: which profiles, and whether private windows, lock with Touch ID, and after
/// how long away. Every control runs its command, like ⌘T.
struct ProfileLockSection: View {
    let model: BrowserModel

    var body: some View {
        Section {
            ForEach(model.profiles.profiles) { profile in
                Toggle(isOn: Binding(
                    get: { model.settings.lockedProfiles.contains(profile.id) },
                    set: { model.perform(CommandInvocation(.profilesSetLock, ["profile": .string(profile.id.uuidString), "enabled": .boolean($0)])) }
                )) {
                    Label(profile.name, systemImage: profile.symbol)
                }
            }
            Toggle("Private windows", isOn: Binding(
                get: { model.settings.locksPrivateWindows },
                set: { model.perform(CommandInvocation(.settingsLockPrivateWindows, ["enabled": .boolean($0)])) }
            ))
            Picker("Lock after", selection: Binding(
                get: { model.settings.lockAfterMinutes },
                set: { model.perform(CommandInvocation(.settingsLockAfter, ["minutes": .integer($0)])) }
            )) {
                ForEach(ProfileLock.afterChoices, id: \.self) { minutes in
                    Text("\(minutes) min away").tag(minutes)
                }
            }
        } header: {
            Text("Lock with Touch ID")
        } footer: {
            Text("What you turn on here is covered at launch and when you come back to Koru after that long away, until Touch ID or your Mac's password unlocks it. Lock now with ⌘T “Lock Profile Now”.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
