import AdBlockRules
@testable import BrowserCore
import Foundation
import Testing

@Suite struct AdBlockCommandsTests {
    /// The AdBlock feature declares its commands; the core's catalog doesn't have them (AR-10).
    @Test func theFeatureDeclaresItsCommands() {
        let ids = Set(AdBlockCommands.descriptors.map(\.id))
        #expect(ids == [.adblockToggleForSite, .adblockStatus])
        #expect(!CommandCatalog.builtIn.contains { ids.contains($0.id) })
    }

    /// Agents see the ad blocker's tools only in a catalog that has the feature's commands.
    @Test func agentsSeeTheToolsOnlyWithTheFeature() {
        let withFeature = MCPServer(catalog: CommandCatalog(CommandCatalog.builtIn + AdBlockCommands.descriptors)).tools.map(\.id)
        #expect(withFeature.contains(.adblockStatus))
        #expect(!withFeature.contains(.adblockToggleForSite))
        #expect(!MCPServer().tools.map(\.id).contains(.adblockStatus))
    }
}
