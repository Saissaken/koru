import Foundation
import Testing
@testable import BrowserCore

/// The built-in commands are declared in several files, one per area. ⌘T and the docs list them in
/// `CommandCatalog.builtIn`'s order, so the split keeps it: the first areas come first, in this order,
/// and each one joins the next where the single list used to.
@Suite struct CommandOrderTests {
    @Test func builtInStartsWithTheFirstAreasInOrder() {
        let ids = CommandCatalog.builtIn.map(\.id)
        #expect(Array(ids.prefix(3)) == [.tabsNew, .tabsPasteAndGo, .tabsOpen])
        let seams: [(CommandID, CommandID)] = [
            (.tabsRecentPrevious, .pageReload),
            (.mediaPictureInPicture, .favoritesToggle),
            (.pageDialog, .agentsStatus),
            (.agentsUnshareTab, .appWhatsNew),
            (.userAgentSetForSite, .libraryShow),
            (.settingsAskWhereToSave, .toastUndo),
        ]
        let pairs = zip(ids, ids.dropFirst()).map { [$0, $1] }
        for (last, first) in seams {
            #expect(pairs.contains([last, first]), "\(last) then \(first)")
        }
        #expect(ids.firstIndex(of: .privateClose) == 203)
    }
}
