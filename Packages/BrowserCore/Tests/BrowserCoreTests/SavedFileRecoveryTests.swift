import Foundation
import Testing
@testable import BrowserCore

/// A damaged entry in a saved file loses that entry, never the whole file or the folders around it.
@Suite struct SavedFileRecoveryTests {
    @Test func aBadTabIsDroppedNotTheSession() throws {
        let good = TabList(tabs: [Tab(url: URL(string: "https://a.example")), Tab(url: URL(string: "https://b.example"))])
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(good)) as? [String: Any])
        var tabs = try #require(json["tabs"] as? [Any])
        tabs.insert(["id": "not a uuid"], at: 1)
        tabs.append(42)
        json["tabs"] = tabs
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.tabs.map(\.id) == good.tabs.map(\.id))
        #expect(decoded.selectedID == good.selectedID)
        #expect(decoded.unreadableOnLoad == 2)
        #expect(try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(good)).unreadableOnLoad == 0)
    }

    @Test func lossyArraysCountWhatTheySkip() throws {
        let decoded = try JSONDecoder().decode(LossyArray<Int>.self, from: Data(#"[1, "two", 3, null, {"x": 4}, [5]]"#.utf8))
        #expect(decoded.elements == [1, 3])
        #expect(decoded.skipped == 4)
    }

    @Test func profilesComeBackFromTheirFolders() {
        let ids = [UUID(), UUID()]
        let list = ProfileList.recovered(folderNames: ids.map(\.uuidString) + [".DS_Store", "notes"])
        #expect(Set(list.profiles.prefix(2).map(\.id)) == Set(ids))
        #expect(list.profiles.map(\.name) == ["Personal", "Profile 2", "Agents"])
        #expect(ids.contains(list.activeID))
        // Agents never land in a recovered profile, which may hold the user's sign-ins.
        #expect(list.agentProfileID == list.profiles[2].id)
        #expect(list.agentsWorkApart)
    }

    @Test func noFoldersMeansAFreshStart() {
        let list = ProfileList.recovered(folderNames: [])
        #expect(list.profiles.map(\.name) == ["Personal"])
    }
}
