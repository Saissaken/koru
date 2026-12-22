import Foundation
import Testing
@testable import BrowserCore

@Suite struct ArcPinRepairTests {
    private func page(_ name: String, _ folder: [String] = []) throws -> ImportedPage {
        ImportedPage(url: try #require(URL(string: "https://\(name).example/")), title: name, folder: folder)
    }

    private func spaces() throws -> [ImportedSpace] {
        [
            ImportedSpace(name: "Work", pinned: [try page("mail"), try page("spec", ["Docs"]), try page("plan", ["Docs"])], open: [try page("news")]),
            ImportedSpace(name: "Home", pinned: [try page("recipes"), try page("garden")]),
        ]
    }

    /// The profiles as an import before the fix made them: everything an everyday tab.
    private func imported(suffix: String = "") throws -> [ArcPinRepair.Candidate] {
        BrowserImport.plan(ImportedBrowser(source: .arc, spaces: try spaces())).profiles.map { planned in
            let tabs = planned.tabs.tabs.map { Tab(url: $0.url, title: $0.title, folder: $0.folder) }
            return ArcPinRepair.Candidate(id: UUID(), name: planned.name + suffix, tabs: TabList(tabs: tabs, selectedID: tabs.first?.id))
        }
    }

    @Test func pinsWhatArcHadPinnedWithoutDuplicates() throws {
        let profiles = try imported()
        let changes = ArcPinRepair.changes(spaces: try spaces(), profiles: profiles)
        #expect(changes.map(\.profile) == profiles.map(\.id))
        let work = try #require(changes.first)
        #expect(work.pinned == 3)
        #expect(work.restored == 0)
        #expect(work.tabs.tabs.map(\.title) == ["mail", "spec", "plan", "news"])
        #expect(work.tabs.pinnedTabs.map(\.folder) == [nil, "Docs", "Docs"])
        #expect(Set(work.tabs.tabs.map(\.id)) == Set(profiles[0].tabs.tabs.map(\.id)))
    }

    @Test func bringsBackWhatCleanUpAndTheArchiveClosed() throws {
        var profiles = try imported()
        let all = profiles[0].tabs.tabs
        // Clean Up closed all but the news: one is in the Archive, one recently closed, one nowhere.
        for tab in all.dropLast() { profiles[0].tabs.close(tab.id) }
        profiles[0].archived = [all[0]]
        profiles[0].closed = [all[1]]
        let work = try #require(ArcPinRepair.changes(spaces: try spaces(), profiles: profiles).first)
        #expect(work.restored == 3)
        #expect(work.reopened == [all[0].id, all[1].id])
        #expect(work.tabs.pinnedTabs.map(\.title) == ["mail", "spec", "plan"])
        #expect(work.tabs.pinnedTabs.map(\.folder) == [nil, "Docs", "Docs"])
        #expect(work.tabs.selected?.title == "news")
    }

    /// Clean Up closed everything, and nothing remembers it: the profile's name is enough.
    @Test func bringsBackAnEmptiedProfile() throws {
        var profiles = try imported(suffix: " (Arc)")
        profiles[0].tabs = TabList()
        let own = ArcPinRepair.Candidate(id: UUID(), name: "Work", tabs: TabList(tabs: [Tab(url: URL(string: "https://else.example/"))]))
        let changes = ArcPinRepair.changes(spaces: try spaces(), profiles: [own] + profiles)
        #expect(changes.map(\.profile) == profiles.map(\.id))
        #expect(changes.first?.restored == 3)
        #expect(changes.first?.tabs.allFolders.allSatisfy { $0.isCollapsed } == true)
    }

    @Test func aSecondRunChangesNothing() throws {
        var profiles = try imported()
        for change in ArcPinRepair.changes(spaces: try spaces(), profiles: profiles) {
            let i = try #require(profiles.firstIndex { $0.id == change.profile })
            profiles[i].tabs = change.tabs
        }
        #expect(try ArcPinRepair.changes(spaces: spaces(), profiles: profiles).isEmpty)
    }

    @Test func findsARenamedProfileAndLeavesOthersAlone() throws {
        var profiles = try imported()
        profiles[0].name = "Office"
        profiles[1].name = "Home (Arc)"
        let other = ArcPinRepair.Candidate(id: UUID(), name: "Mine", tabs: TabList(tabs: [Tab(url: URL(string: "https://else.example/"))]))
        let changes = ArcPinRepair.changes(spaces: try spaces(), profiles: [other] + profiles)
        #expect(Set(changes.map(\.profile)) == Set(profiles.map(\.id)))
        #expect(try ArcPinRepair.changes(spaces: spaces(), profiles: [other]).isEmpty)
    }

    @Test func aFavoritesTabStaysTheFavorites() throws {
        var profiles = try imported()
        profiles[1].owned = [profiles[1].tabs.tabs[0].id]
        let home = try #require(ArcPinRepair.changes(spaces: try spaces(), profiles: profiles).last)
        #expect(home.pinned == 1)
        #expect(home.restored == 0)
        #expect(home.tabs.pinnedTabs.map(\.title) == ["garden"])
    }
}
