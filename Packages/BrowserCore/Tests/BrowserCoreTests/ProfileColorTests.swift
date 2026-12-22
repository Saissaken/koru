import Foundation
import Testing
@testable import BrowserCore

@Suite struct ProfileColorTests {
    @Test func parsesNamesIgnoringCase() {
        #expect(ProfileColor.parse("Blue") == .some(.blue))
        #expect(ProfileColor.parse(" teal ") == .some(.teal))
    }

    @Test func noneClearsTheColor() {
        #expect(ProfileColor.parse("none") == .some(nil))
        #expect(ProfileColor.parse("") == .some(nil))
    }

    @Test func unknownNameIsRejected() {
        #expect(ProfileColor.parse("chartreuse") == nil)
    }

    @Test func suggestedSkipsTakenColors() {
        #expect(ProfileColor.suggested(avoiding: []) == .blue)
        #expect(ProfileColor.suggested(avoiding: [.blue, nil, .purple]) == .pink)
        #expect(ProfileColor.suggested(avoiding: ProfileColor.allCases) == nil)
    }

    @Test func profilesSavedBeforeColorsStillLoad() throws {
        let json = #"{"profiles":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Work","symbol":"briefcase"}]}"#
        let list = try JSONDecoder().decode(ProfileList.self, from: Data(json.utf8))
        #expect(list.active.name == "Work")
        #expect(list.active.color == nil)
    }

    @Test func unknownColorKeepsTheProfile() throws {
        let json = #"{"profiles":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Work","symbol":"briefcase","color":"ultraviolet"}]}"#
        let list = try JSONDecoder().decode(ProfileList.self, from: Data(json.utf8))
        #expect(list.active.name == "Work")
        #expect(list.active.color == nil)
    }

    @Test func colorSurvivesSavingAndBackups() throws {
        var list = ProfileList()
        list.update(list.activeID) { $0.color = .green }
        let decoded = try JSONDecoder().decode(ProfileList.self, from: JSONEncoder().encode(list))
        #expect(decoded.active.color == .green)
        let backup = ProfileBackup(profile: decoded.active, tabs: TabList())
        #expect(backup.importable(existingNames: []).0.color == .green)
    }
}
