import Foundation
import Testing
@testable import BrowserCore

@Suite struct ChromiumBrowsersTests {
    @Test func everyChromiumBrowserHasItsFoldersAndKeychainItem() {
        for source in ImportSource.allCases where source.isChromium {
            #expect(!source.chromiumUserDataCandidates.isEmpty)
            #expect(source.keychainService?.hasSuffix("Safe Storage") == true)
            #expect(source.chromiumUserDataCandidates.allSatisfy { $0.hasPrefix("Library/Application Support/") })
        }
        #expect(!ImportSource.safari.isChromium)
        #expect(ImportSource.safari.chromiumUserDataCandidates.isEmpty)
    }

    @Test func profileFoldersLiveWhereEachBrowserKeepsThem() {
        #expect(ImportSource.brave.chromiumUserData == "Library/Application Support/BraveSoftware/Brave-Browser")
        #expect(ImportSource.edge.chromiumUserData == "Library/Application Support/Microsoft Edge")
        #expect(ImportSource.vivaldi.chromiumUserData == "Library/Application Support/Vivaldi")
        #expect(ImportSource.arc.chromiumUserData == "Library/Application Support/Arc/User Data")
        #expect(ImportSource.dia.chromiumUserDataCandidates == ["Library/Application Support/Dia/User Data", "Library/Application Support/Dia"])
    }

    @Test func browsersAreNamedByIdOrName() {
        #expect(ImportSource(argument: "Brave") == .brave)
        #expect(ImportSource(argument: " microsoft edge ") == .edge)
        #expect(ImportSource(argument: "dia") == .dia)
        #expect(ImportSource(argument: "netscape") == nil)
    }
}
