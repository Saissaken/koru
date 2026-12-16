#if DEBUG
import BrowserCore
import Foundation

/// Profile edits in the real app: reordering (`profiles.move`, from an agent) and the sidebar
/// color (`profiles.setColor`, from the user).
extension SmokeTest {
    static func checkProfileEdits(model: BrowserModel, agent: CommandSource, startProfile: Profile.ID) async throws {
        guard model.profiles.profiles.count >= 2 else { return try expect(false, "two profiles to reorder") }
        let profiles = model.profiles.profiles.map(\.id)
        _ = try await model.run(CommandInvocation(.profilesMove, ["profile": .string(profiles[1].uuidString), "index": .integer(0)]), from: agent)
        try expect(model.profiles.profiles.first?.id == profiles[1], "profiles.move reorders profiles")
        model.switchProfile(position: 0)
        try expect(model.activeProfile.id == profiles[1], "⌃1 follows the new order")
        model.moveProfile(profiles[1], to: 1)
        model.switchProfile(to: startProfile)
        _ = try await model.run(CommandInvocation(.profilesSetColor, ["color": .string("teal")]))
        try expect(model.activeProfile.color == .teal, "profiles.setColor tints the active profile")
        _ = try await model.run(CommandInvocation(.profilesSetColor, ["color": .string("none")]))
        try expect(model.activeProfile.color == nil, "profiles.setColor none removes the tint")
    }
}
#endif
