#if DEBUG
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Profile edits in the real app: reordering (`profiles.move`), the sidebar color
/// (`profiles.setColor`), the icon (`profiles.setSymbol`), renaming (`profiles.rename`) and deleting (`profiles.delete`).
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
        let oldSymbol = model.activeProfile.symbol
        _ = try await model.run(CommandInvocation(.profilesSetSymbol, ["symbol": .string("leaf")]))
        try expect(model.activeProfile.symbol == "leaf", "profiles.setSymbol changes the active profile's icon")
        let unknown = (try? await model.run(CommandInvocation(.profilesSetSymbol, ["symbol": .string("not.a.symbol")]))) == nil
        try expect(unknown && model.activeProfile.symbol == "leaf", "profiles.setSymbol refuses an icon Settings doesn't offer")
        model.updateProfile(model.activeProfile.id) { $0.symbol = oldSymbol }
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
        // A sleeping tab's copy of its page, as the spare profile would leave it (DATA2-1).
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let copies = SleepingCopy.folder(inCaches: caches, profile: spare)
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        try Data("%PDF-1.4".utf8).write(to: copies.appendingPathComponent(SleepingCopy.fileName(for: UUID())))
        _ = try await model.run(delete)
        try expect(model.profiles.profile(spare) == nil, "profiles.delete removes the profile")
        try expect(!FileManager.default.fileExists(atPath: copies.path), "profiles.delete removes its sleeping tabs' page copies")
    }

    static func checkProfiles(model: BrowserModel) async throws {
        let personal = model.activeProfile.id
        model.addProfile()
        let work = model.activeProfile.id
        try expect(work != personal && model.tabs.isEmpty && model.commandBar != nil, "a new profile starts empty with the command bar")
        try perform(model, "example.com", expecting: "open")
        try await waitUntil("the new profile loads its own page") { model.tabs.selected?.displayTitle == "Example Domain" }

        model.switchProfile(position: 0)
        try expect(model.activeProfile.id == personal && model.tabs.tabs.count == 2, "⌃1 goes back to the first profile and its tabs")

        guard let backup = model.exportBackup(of: work) else { return try expect(false, "export a profile") }
        let imported = try model.importBackup(backup.encoded())
        try expect(model.activeProfile.id == imported.id && model.tabs.tabs.count == 1, "importing a backup adds a profile with its tabs")

        await model.deleteProfile(imported.id)
        try expect(model.profiles.profile(imported.id) == nil && model.profiles.profiles.count == 2, "deleting a profile removes it")
    }

    /// Sites that always open in one profile: typed or opened addresses, and clicked links.
    static func checkSiteRules(model: BrowserModel) async throws {
        let before = model.activeProfile.id
        model.switchProfile(position: 0)
        let personal = model.activeProfile.id
        guard let work = model.profiles.profiles.first(where: { $0.id != personal }) else { return try expect(false, "a second profile for site rules") }

        try await model.run(CommandInvocation(.sitesSetProfile, ["profile": .string(work.name), "site": .string("www.example.org")]))
        let list = try await model.run(CommandInvocation(.sitesList)).text
        try expect(list.contains("\"example.org\"") && list.contains(work.id.uuidString), "sites.list shows the new rule")
        model.openInNewTab(URL(string: "https://example.org/")!)
        try expect(model.activeProfile.id == work.id && model.tabs.selected?.url?.host == "example.org", "a site with a rule opens in its profile")

        model.switchProfile(to: personal)
        model.go(to: "example.com")
        try await waitUntil("example.com loads in the first profile") {
            model.tabs.selected?.displayTitle == "Example Domain" && model.selectedPage?.state.isLoading == false
        }
        try expect(model.suggestions(for: "always open").contains { $0.id.hasPrefix("command:sites.setProfile") }, "⌘T offers Always Open Site in Profile")
        try await model.run(CommandInvocation(.sitesSetProfile, ["profile": .string(work.id.uuidString), "site": .string("iana.org")]))
        _ = try await model.selectedPage?.webView.evaluateJavaScript("document.querySelector('a').click(); true")
        try await waitUntil("a clicked link to a site with a rule opens in its profile") {
            model.activeProfile.id == work.id && model.tabs.selected?.url?.host?.hasSuffix("iana.org") == true
        }
        model.switchProfile(to: personal)
        try expect(model.tabs.selected?.url?.host == "example.com", "the page with the link stays where it was")

        try await model.run(CommandInvocation(.sitesClearProfile, ["site": .string("example.org")]))
        try await model.run(CommandInvocation(.sitesClearProfile, ["site": .string("iana.org")]))
        try expect(model.siteRules.rules.isEmpty, "sites.clearProfile removes rules")
        model.switchProfile(to: before)
    }
}
#endif
