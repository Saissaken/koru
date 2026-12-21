import Foundation
import Testing
@testable import BrowserCore

@Suite struct SettingsPaneTests {
    @Test func emptyQueryListsEveryPane() {
        #expect(SettingsPane.matching("") == SettingsPane.allCases)
        #expect(SettingsPane.matching("   ") == SettingsPane.allCases)
    }

    @Test func findsByTitleAndKeyword() {
        #expect(SettingsPane.matching("upd") == [.updates])
        #expect(SettingsPane.matching("Nightly") == [.updates])
        #expect(SettingsPane.matching("claude") == [.agents])
        #expect(SettingsPane.matching("duckduckgo") == [.general])
        #expect(SettingsPane.matching("crash") == [.privacy])
    }

    @Test func everyWordMustMatch() {
        #expect(SettingsPane.matching("sidebar right") == [.appearance])
        #expect(SettingsPane.matching("sidebar nightly").isEmpty)
    }

    @Test func usesLocalizedTitles() {
        #expect(SettingsPane.matching("options", titles: [.general: "Options"]) == [.general])
    }

    @Test func settingsOpenTakesAPane() throws {
        let command = try #require(CommandCatalog.builtIn.first { $0.id == .settingsOpen })
        #expect(command.arguments.map(\.name) == ["pane"])
        #expect(command.arguments.first?.isRequired == false)
    }
}
