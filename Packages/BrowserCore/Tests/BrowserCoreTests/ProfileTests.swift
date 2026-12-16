import Foundation
import Testing
@testable import BrowserCore

@Suite struct ProfileTests {
    @Test func alwaysHasOneProfile() {
        let list = ProfileList()
        #expect(list.profiles.count == 1)
        #expect(list.active.name == "Personal")
    }

    @Test func cannotRemoveLastProfile() {
        var list = ProfileList()
        #expect(list.remove(list.activeID) == nil)
        #expect(list.profiles.count == 1)
    }

    @Test func removingActiveActivatesNeighbor() {
        var list = ProfileList()
        let personal = list.activeID
        let work = list.add(Profile(name: "Work"))
        #expect(list.activeID == work)
        list.remove(work)
        #expect(list.activeID == personal)
    }

    @Test func suggestedNameSkipsTaken() {
        var list = ProfileList()
        list.add(Profile(name: "Profile 2"))
        #expect(list.suggestedName() == "Profile 3")
    }

    @Test func blankNameGetsReplaced() {
        var list = ProfileList()
        let id = list.activeID
        list.update(id) { $0.name = "   " }
        #expect(!list.active.name.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    @Test func activatePosition() {
        var list = ProfileList()
        let first = list.activeID
        list.add(Profile(name: "Work"))
        list.activate(position: 0)
        #expect(list.activeID == first)
        list.activate(position: 5)
        #expect(list.activeID == first)
    }

    @Test func decodeKeepsValidActiveAndFixesInvalid() throws {
        var list = ProfileList()
        let work = list.add(Profile(name: "Work"))
        let data = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(ProfileList.self, from: data).activeID == work)

        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object["activeID"] = UUID().uuidString
        let fixed = try JSONDecoder().decode(ProfileList.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(fixed.activeID == fixed.profiles[0].id)
    }

    @Test func emptyFileDecodesToDefault() throws {
        let list = try JSONDecoder().decode(ProfileList.self, from: Data("{}".utf8))
        #expect(list.profiles.count == 1)
    }
}

@Suite struct ProfileBackupTests {
    func sample() -> ProfileBackup {
        var tabs = TabList()
        tabs.open(Tab(url: URL(string: "https://a.com"), title: "A"), at: Date(timeIntervalSince1970: 1))
        let b = tabs.open(Tab(url: URL(string: "https://b.com"), title: "B"), at: Date(timeIntervalSince1970: 2))
        tabs.select(b, at: Date(timeIntervalSince1970: 3))
        return ProfileBackup(profile: Profile(name: "Work", symbol: "briefcase"), tabs: tabs, exportedAt: Date(timeIntervalSince1970: 4))
    }

    @Test func roundTrip() throws {
        let backup = sample()
        #expect(try ProfileBackup.decode(backup.encoded()) == backup)
    }

    @Test func rejectsGarbageAndNewerFormats() throws {
        #expect(throws: ProfileBackup.ImportError.unreadable) { try ProfileBackup.decode(Data("nope".utf8)) }
        var future = sample()
        future.format = 99
        let data = try future.encoded()
        #expect(throws: ProfileBackup.ImportError.newerFormat(99)) { try ProfileBackup.decode(data) }
    }

    @Test func importGetsFreshIdsAndUniqueName() {
        let backup = sample()
        let (profile, tabs) = backup.importable(existingNames: ["Work", "Work 2"])
        #expect(profile.name == "Work 3")
        #expect(profile.id != backup.profile.id)
        #expect(profile.symbol == "briefcase")
        #expect(tabs.tabs.map(\.url) == backup.tabs.tabs.map(\.url))
        #expect(Set(tabs.tabs.map(\.id)).isDisjoint(with: backup.tabs.tabs.map(\.id)))
        #expect(tabs.selected?.title == "B")
    }
}
