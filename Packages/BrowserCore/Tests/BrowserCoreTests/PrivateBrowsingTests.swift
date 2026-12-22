import Foundation
import Testing
@testable import BrowserCore
import AdBlockRules

@Suite struct PrivateBrowsingTests {
    @Test func privateCommandsAreForTheUserOnly() throws {
        let catalog = CommandCatalog()
        for id in [CommandID.privateOpen, .privateClose] {
            let descriptor = try #require(catalog.descriptor(id))
            #expect(!descriptor.availableToAgents)
            #expect(descriptor.showsInCommandBar)
        }
    }

    @Test func leavingIsOnlyPossibleWhilePrivate() {
        #expect(!PrivateBrowsing.allows(.privateClose, isPrivate: false))
        #expect(PrivateBrowsing.allows(.privateClose, isPrivate: true))
        #expect(PrivateBrowsing.allows(.privateOpen, isPrivate: false))
        #expect(PrivateBrowsing.allows(.privateOpen, isPrivate: true))
    }

    @Test func commandsThatWouldWriteToTheProfileAreRefused() {
        for id in [CommandID.favoritesToggle, .profilesSwitch, .profilesSwitchPosition, .profilesNew, .profilesImport, .adblockToggleForSite] {
            #expect(!PrivateBrowsing.allows(id, isPrivate: true))
            #expect(PrivateBrowsing.allows(id, isPrivate: false))
        }
        #expect(PrivateBrowsing.allows(.tabsNew, isPrivate: true))
        #expect(PrivateBrowsing.allows(.permissionsSet, isPrivate: true))
    }

    @Test func commandBarOffersOnlyWhatFits() {
        #expect(PrivateBrowsing.offers(.privateOpen, isPrivate: false))
        #expect(!PrivateBrowsing.offers(.privateClose, isPrivate: false))
        #expect(!PrivateBrowsing.offers(.privateOpen, isPrivate: true))
        #expect(PrivateBrowsing.offers(.privateClose, isPrivate: true))
        #expect(!PrivateBrowsing.offers(.favoritesToggle, isPrivate: true))
        #expect(PrivateBrowsing.offers(.pageReload, isPrivate: true))
    }

    @Test func blockedCommandsExist() {
        let ids = Set(CommandCatalog.everyCommand.map(\.id))
        #expect(PrivateBrowsing.blockedCommands.isSubset(of: ids))
    }
}
