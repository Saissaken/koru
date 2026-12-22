#if DEBUG
import BrowserCore
import Foundation

/// Profile edits in the real app: reordering (`profiles.move`), the sidebar color
/// (`profiles.setColor`), renaming (`profiles.rename`) and deleting (`profiles.delete`).
extension SmokeTest {
    static func checkProfileEdits(model: BrowserModel, startProfile: Profile.ID) async throws {
        guard model.profiles.profiles.count >= 2 else { return try expect(false, "two profiles to reorder") }
        let profiles = model.profiles.profiles.map(\.id)
        _ = try await model.run(CommandInvocation(.profilesMove, ["profile": .string(profiles[1].uuidString), "index": .integer(0)]))
        try expect(model.profiles.profiles.first?.id == profiles[1], "profiles.move reorders profiles")
        model.switchProfile(position: 0)
        try expect(model.activeProfile.id == profiles[1], "⌃1 follows the new order")
        model.moveProfile(profiles[1], to: 1)
        model.switchProfile(to: startProfile)
        _ = try await model.run(CommandInvocation(.profilesSetColor, ["color": .string("teal")]))
        try expect(model.activeProfile.color == .teal, "profiles.setColor tints the active profile")
        _ = try await model.run(CommandInvocation(.profilesSetColor, ["color": .string("none")]))
        try expect(model.activeProfile.color == nil, "profiles.setColor none removes the tint")
        try await checkProfileRenameAndDelete(model: model)
    }

    private static func checkProfileRenameAndDelete(model: BrowserModel) async throws {
        let oldName = model.activeProfile.name
        _ = try await model.run(CommandInvocation(.profilesRename, ["name": .string("  Smoke Renamed  ")]))
        try expect(model.activeProfile.name == "Smoke Renamed", "profiles.rename renames the active profile, trimmed")
        _ = try await model.run(CommandInvocation(.profilesRename, ["name": .string(oldName)]))
        let start = model.activeProfile.id
        _ = try await model.run(CommandInvocation(.profilesNew, ["name": .string("Smoke Spare")]))
        let spare = model.activeProfile.id
        model.switchProfile(to: start)
        let delete = CommandInvocation(.profilesDelete, ["profile": .string(spare.uuidString)])
        let refused = (try? await model.run(delete, from: .agent("Smoke"))) == nil
        try expect(refused && model.profiles.profile(spare) != nil, "agents can't delete a profile")
        _ = try await model.run(delete)
        try expect(model.profiles.profile(spare) == nil, "profiles.delete removes the profile")
    }
}
#endif
