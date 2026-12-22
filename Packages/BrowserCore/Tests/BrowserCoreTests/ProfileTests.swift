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

    @Test func uniqueNameCountsFromTheStart() {
        #expect(ProfileList.uniqueName("Work", startingAt: 2, notIn: []) == "Work 2")
        #expect(ProfileList.uniqueName("Work", startingAt: 2, notIn: ["Work", "Work 2", "Work 3"]) == "Work 4")
        #expect(ProfileList.uniqueName("Profile", startingAt: 5, notIn: ["Profile 2"]) == "Profile 5")
    }

    @Test func typedNameIsCleaned() {
        #expect(ProfileList.cleanedName("  Work \n") == "Work")
        #expect(ProfileList.cleanedName("Side project") == "Side project")
        #expect(ProfileList.cleanedName(" \n ") == nil)
        #expect(ProfileList.cleanedName(nil) == nil)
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

    @Test func aListWithoutReadableProfilesIsUnreadable() {
        // The store sets such a file aside and the app rebuilds the list from the profile folders.
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ProfileList.self, from: Data("{}".utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ProfileList.self, from: Data(#"{"profiles":[]}"#.utf8)) }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ProfileList.self, from: Data(#"{"profiles":[{"name":"No id"}]}"#.utf8))
        }
    }
}

@Suite struct ProfileBackupTests {
    func sample() -> ProfileBackup {
        var tabs = TabList()
        tabs.open(Tab(url: URL(string: "https://a.com"), title: "A"), at: Date(timeIntervalSince1970: 1))
        let b = tabs.open(Tab(url: URL(string: "https://b.com"), title: "B"), at: Date(timeIntervalSince1970: 2))
        tabs.select(b, at: Date(timeIntervalSince1970: 3))
        var library = ProfileLibrary()
        library.addFavorite(url: URL(string: "https://mail.example.com")!, title: "Mail")
        return ProfileBackup(profile: Profile(name: "Work", symbol: "briefcase"), tabs: tabs, library: library, exportedAt: Date(timeIntervalSince1970: 4))
    }

    @Test func roundTrip() throws {
        let backup = sample()
        #expect(try ProfileBackup.decode(backup.encoded()) == backup)
    }

    @Test func backupsWithoutFavoritesStillImport() throws {
        var backup = sample()
        backup.library = nil
        let decoded = try ProfileBackup.decode(backup.encoded())
        #expect(decoded.importable(existingNames: []).2.favorites.isEmpty)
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
        let (profile, tabs, library) = backup.importable(existingNames: ["Work", "Work 2"])
        #expect(library.favorites.map(\.title) == ["Mail"])
        #expect(library.favorites[0].id != backup.library?.favorites[0].id)
        #expect(profile.name == "Work 3")
        #expect(profile.id != backup.profile.id)
        #expect(profile.symbol == "briefcase")
        #expect(tabs.tabs.map(\.url) == backup.tabs.tabs.map(\.url))
        #expect(Set(tabs.tabs.map(\.id)).isDisjoint(with: backup.tabs.tabs.map(\.id)))
        #expect(tabs.selected?.title == "B")
    }

    @Test func importKeepsTabNames() throws {
        var backup = sample()
        let first = try #require(backup.tabs.tabs.first?.id)
        backup.tabs.update(first) { $0.customTitle = "Taxes" }
        let (_, tabs, _) = backup.importable(existingNames: [])
        #expect(tabs.tabs.first?.displayTitle == "Taxes")
    }
}
