import Foundation
import Testing
@testable import BrowserCore

@Suite struct ArcSidebarTests {
    /// A small StorableSidebar.json: two spaces (one on another Arc profile), nested folders,
    /// a split view, open tabs and favorites for both profiles.
    static let sidebar = """
    {"sidebar": {"containers": [
      {"global": {}},
      {"spaces": [
         "S1", {"id": "S1", "title": "Work", "profile": {"default": true},
                "newContainerIDs": [{"pinned": {}}, "P1", {"unpinned": {"_0": {"shared": {}}}}, "U1"]},
         "S2", {"id": "S2", "title": "", "profile": {"custom": {"_0": {"directoryBasename": "Profile 1"}}},
                "containerIDs": ["pinned", "P2", "unpinned", "U2"]}
       ],
       "items": [
         "P1", {"id": "P1", "childrenIds": ["T1", "F1", "SV"], "data": {"itemContainer": {}}},
         "T1", {"id": "T1", "parentID": "P1", "title": null, "data": {"tab": {"savedURL": "https://mail.example.com/", "savedTitle": "Mail"}}},
         "F1", {"id": "F1", "parentID": "P1", "title": "Projects", "childrenIds": ["F2", "T2"], "data": {"list": {}}},
         "F2", {"id": "F2", "parentID": "F1", "title": "Docs", "childrenIds": ["T3"], "data": {"list": {}}},
         "T3", {"id": "T3", "parentID": "F2", "title": "Spec", "data": {"tab": {"savedURL": "https://docs.example.com/spec", "savedTitle": "Old"}}},
         "T2", {"id": "T2", "parentID": "F1", "data": {"tab": {"savedURL": "https://tracker.example.com/", "savedTitle": "Tracker"}}},
         "SV", {"id": "SV", "parentID": "P1", "childrenIds": ["T4", "T5"], "data": {"splitView": {}}},
         "T4", {"id": "T4", "parentID": "SV", "data": {"tab": {"savedURL": "https://left.example.com/", "savedTitle": "Left"}}},
         "T5", {"id": "T5", "parentID": "SV", "data": {"tab": {"savedURL": "arc://settings", "savedTitle": "Settings"}}},
         "U1", {"id": "U1", "childrenIds": ["T6"], "data": {"itemContainer": {}}},
         "T6", {"id": "T6", "parentID": "U1", "data": {"tab": {"savedURL": "https://news.example.com/", "savedTitle": "News"}}},
         "P2", {"id": "P2", "childrenIds": [], "data": {}},
         "T7", {"id": "T7", "parentID": "P2", "data": {"tab": {"savedURL": "https://home.example.com/", "savedTitle": "Home"}}},
         "U2", {"id": "U2", "data": {}},
         "A1", {"id": "A1", "childrenIds": ["T8"], "data": {}},
         "T8", {"id": "T8", "parentID": "A1", "data": {"tab": {"savedURL": "https://calendar.example.com/", "savedTitle": "Calendar"}}},
         "A2", {"id": "A2", "childrenIds": ["T9"], "data": {}},
         "T9", {"id": "T9", "parentID": "A2", "data": {"tab": {"savedURL": "https://music.example.com/", "savedTitle": "Music"}}}
       ],
       "topAppsContainerIDs": [{"default": {}}, "A1", {"custom": {"_0": {"directoryBasename": "Profile 1"}}}, "A2"]
      }
    ]}}
    """

    @Test func readsSpacesWithNestedFoldersInOrder() throws {
        let contents = try ArcSidebar.parse(Data(Self.sidebar.utf8))
        #expect(contents.spaces.map(\.name) == ["Work", "Space 1"])
        let work = contents.spaces[0]
        #expect(work.profileFolder == "Default")
        #expect(work.pinned.map(\.title) == ["Mail", "Spec", "Tracker", "Left"])
        #expect(work.pinned.map(\.folder) == [[], ["Projects", "Docs"], ["Projects"], []])
        #expect(work.open.map(\.url.host) == ["news.example.com"])
    }

    @Test func readsOlderContainerIDsAndChildrenThatOnlyNameTheirParent() throws {
        let contents = try ArcSidebar.parse(Data(Self.sidebar.utf8))
        let second = contents.spaces[1]
        #expect(second.profileFolder == "Profile 1")
        #expect(second.pinned.map(\.title) == ["Home"])
        #expect(second.open.isEmpty)
    }

    @Test func readsFavoritesPerProfile() throws {
        let contents = try ArcSidebar.parse(Data(Self.sidebar.utf8))
        #expect(contents.favorites["Default"]?.map(\.title) == ["Calendar"])
        #expect(contents.favorites["Profile 1"]?.map(\.title) == ["Music"])
    }

    @Test func readsTheSyncStateLayout() throws {
        let json = """
        {"sidebarSyncState": {
          "container": {"value": {"orderedSpaceIDs": ["B", "A"], "topAppsContainerIDs": []}},
          "spaceModels": ["A", {"value": {"id": "A", "title": "Alpha", "newContainerIDs": [{"pinned": {}}, "PA"]}},
                          "B", {"value": {"id": "B", "title": "Beta", "newContainerIDs": [{"pinned": {}}, "PB"]}}],
          "items": ["PA", {"value": {"id": "PA", "childrenIds": ["X"]}},
                    "X", {"value": {"id": "X", "parentID": "PA", "data": {"tab": {"savedURL": "https://x.example.com/"}}}},
                    "PB", {"value": {"id": "PB", "childrenIds": []}}]
        }}
        """
        let contents = try ArcSidebar.parse(Data(json.utf8))
        #expect(contents.spaces.map(\.name) == ["Beta", "Alpha"])
        #expect(contents.spaces[1].pinned.map(\.url.host) == ["x.example.com"])
    }

    /// Arc stops working on 2026-12-22: with its spaces file gone, its profiles on disk still come over.
    @Test func withoutTheSpacesFileEveryProfileOnDiskComesOver() throws {
        #expect(ArcSidebar.profileFolders(.empty, onDisk: ["Default", "Profile 1"]) == ["Default", "Profile 1"])
        let contents = try ArcSidebar.parse(Data(Self.sidebar.utf8))
        let folders = ArcSidebar.profileFolders(contents, onDisk: ["Default", "Profile 9"])
        #expect(!folders.contains("Profile 9"))
        #expect(Set(folders) == Set(contents.spaces.map(\.profileFolder) + contents.favorites.keys))
        let plan = BrowserImport.plan(ImportedBrowser(source: .arc, profiles: [ImportedProfile(folder: "Default", name: "Work")]))
        #expect(plan.profiles.count == 1)
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: ArcSidebar.ParseError.notArcSidebar) { try ArcSidebar.parse(Data("[1, 2]".utf8)) }
        #expect(throws: ArcSidebar.ParseError.notArcSidebar) { try ArcSidebar.parse(Data("{\"a\": 1}".utf8)) }
    }

    @Test func survivesItemsThatPointAtEachOther() throws {
        let json = """
        {"sidebar": {"containers": [{"spaces": ["S", {"id": "S", "title": "Loop", "newContainerIDs": [{"pinned": {}}, "P"]}],
          "items": ["P", {"id": "P", "childrenIds": ["F"]},
                    "F", {"id": "F", "parentID": "P", "title": "F", "childrenIds": ["P", "F"], "data": {"list": {}}}]}]}}
        """
        let contents = try ArcSidebar.parse(Data(json.utf8))
        #expect(contents.spaces[0].pinned.isEmpty)
    }
}

@Suite struct ChromiumDataTests {
    @Test func convertsChromiumTime() {
        // 13_000_000_000_000_000 µs after 1601 is 2012-12-14 23:06:40 UTC.
        let date = ChromiumData.date(13_000_000_000_000_000)
        #expect(date.map { Int($0.timeIntervalSince1970) } == 1_355_526_400)
        #expect(ChromiumData.date(0) == nil)
    }

    @Test func readsBookmarksWithFolders() throws {
        let json = """
        {"roots": {
          "bookmark_bar": {"name": "Bookmarks bar", "type": "folder", "children": [
             {"type": "url", "name": "Swift", "url": "https://swift.org/", "date_added": "13000000000000000"},
             {"type": "folder", "name": "Recipes", "children": [
                {"type": "url", "name": "", "url": "https://food.example.com/pie"},
                {"type": "url", "name": "Script", "url": "javascript:alert(1)"}]}]},
          "other": {"name": "", "type": "folder", "children": [{"type": "url", "name": "Other", "url": "http://other.example.com/"}]},
          "synced": {"name": "Mobile bookmarks", "type": "folder", "children": []}
        }}
        """
        let pages = try ChromiumData.bookmarks(Data(json.utf8))
        #expect(pages.map(\.title) == ["Swift", "https://food.example.com/pie", "Other"])
        #expect(pages.map(\.folder) == [["Bookmarks bar"], ["Bookmarks bar", "Recipes"], ["Other Bookmarks"]])
        #expect(pages[0].addedAt != nil)
    }

    @Test func readsProfileNamesInChromiumsOrder() throws {
        let json = """
        {"profile": {"profiles_order": ["Profile 1", "Default"],
                     "info_cache": {"Default": {"name": "Personal"}, "Profile 1": {"name": "Work"}, "Profile 3": {"name": ""}}}}
        """
        let profiles = try ChromiumData.profiles(localState: Data(json.utf8))
        #expect(profiles.map(\.folder) == ["Profile 1", "Default", "Profile 3"])
        #expect(profiles.map(\.name) == ["Work", "Personal", "Profile 3"])
    }

    @Test func profileFoldersOutsideTheDataFolderAreLeftOut() throws {
        let json = #"""
        {"profile": {"profiles_order": ["../../Library/Keychains", "Default", "/etc", ".."],
                     "info_cache": {"Default": {"name": "Personal"}, "../../Library/Keychains": {"name": "Evil"},
                                    "/etc": {"name": "Root"}, "..": {"name": "Up"}, "a\\b": {"name": "Back"},
                                    "Profile 2": {"name": "Ok"}}}}
        """#
        let profiles = try ChromiumData.profiles(localState: Data(json.utf8))
        #expect(profiles.map(\.folder) == ["Default", "Profile 2"])
        #expect(ChromiumData.isProfileFolder("Profile 1"))
        #expect(!ChromiumData.isProfileFolder(""))
        #expect(!ChromiumData.isProfileFolder("."))
        #expect(!ChromiumData.isProfileFolder("x\ny"))
        #expect(!ChromiumData.isProfileFolder(String(repeating: "a", count: 256)))
        #expect(ArcSidebar.profileFolder(["custom": ["_0": ["directoryBasename": "../../.ssh"]]]) == "Default")
        #expect(ArcSidebar.profileFolder(["custom": ["_0": ["directoryBasename": "Profile 4"]]]) == "Profile 4")
    }

    @Test func historyRowsKeepOnlyWebPages() {
        let entry = ChromiumData.historyEntry(url: "https://a.example.com/", title: nil, visitCount: 0, lastVisitTime: 13_000_000_000_000_000)
        #expect(entry?.visitCount == 1)
        #expect(entry?.title.isEmpty == true)
        #expect(ChromiumData.historyEntry(url: "chrome://settings", title: "S", visitCount: 3, lastVisitTime: 1) == nil)
    }

    @Test func findsTheCiphertextAfterThePrefix() {
        #expect(ChromiumData.ciphertext(Data("v10abc".utf8)) == Data("abc".utf8))
        #expect(ChromiumData.ciphertext(Data("v11abc".utf8)) == Data("abc".utf8))
        #expect(ChromiumData.ciphertext(Data("v20abc".utf8)) == nil)
        #expect(ChromiumData.ciphertext(Data("v10".utf8)) == nil)
    }

    @Test func cookieValueDropsTheDomainHashFromVersion24() {
        let hash = Data(repeating: 7, count: 32)
        #expect(ChromiumData.cookieValue(plain: "", decrypted: hash + Data("token".utf8), databaseVersion: 24) == "token")
        #expect(ChromiumData.cookieValue(plain: "", decrypted: Data("token".utf8), databaseVersion: 23) == "token")
        #expect(ChromiumData.cookieValue(plain: "plain", decrypted: nil, databaseVersion: 24) == "plain")
        #expect(ChromiumData.cookieValue(plain: "", decrypted: Data("short".utf8), databaseVersion: 24) == nil)
        #expect(ChromiumData.cookieValue(plain: "", decrypted: nil, databaseVersion: 24) == nil)
    }

    @Test func cookieRowsBecomeCookies() {
        let session = ChromiumData.cookie(host: ".example.com", name: "sid", value: "1", path: "", expiresUTC: 13_000_000_000_000_000,
                                          isPersistent: false, isSecure: true, isHTTPOnly: true, sameSite: 1)
        #expect(session.expires == nil)
        #expect(session.path == "/")
        #expect(session.sameSite == .lax)
        #expect(session.site == "example.com")
        let lasting = ChromiumData.cookie(host: "a.example.com", name: "x", value: "1", path: "/p", expiresUTC: 13_000_000_000_000_000,
                                          isPersistent: true, isSecure: false, isHTTPOnly: false, sameSite: -1)
        #expect(lasting.expires != nil)
        #expect(lasting.sameSite == nil)
        #expect(!lasting.isUsable(at: Date(timeIntervalSince1970: 1_400_000_000)))
        #expect(lasting.isUsable(at: Date(timeIntervalSince1970: 1_300_000_000)))
    }
}

@Suite struct ImportPlanTests {
    let now = Date(timeIntervalSince1970: 2_000_000_000)

    func browser() throws -> ImportedBrowser {
        let contents = try ArcSidebar.parse(Data(ArcSidebarTests.sidebar.utf8))
        let visit = HistoryEntry(url: URL(string: "https://visited.example.com/")!, title: "Visited", lastVisitedAt: now, visitCount: 4)
        let bookmark = ImportedPage(url: URL(string: "https://saved.example.com/")!, title: "Saved", folder: ["Bookmarks Bar"])
        return ImportedBrowser(source: .arc, spaces: contents.spaces, profiles: [
            ImportedProfile(folder: "Default", name: "Personal", favorites: contents.favorites["Default"] ?? [],
                            bookmarks: [bookmark], history: [visit]),
            ImportedProfile(folder: "Profile 1", name: "Side", favorites: contents.favorites["Profile 1"] ?? []),
        ])
    }

    @Test func eachSpaceBecomesAProfileWithItsTabsAndFolders() throws {
        let plan = BrowserImport.plan(try browser(), spaces: .profiles, existingNames: ["Work"], now: now)
        #expect(plan.profiles.map(\.name) == ["Work (Arc)", "Space 1"])
        let work = plan.profiles[0]
        #expect(work.tabs.tabs.map(\.title) == ["Mail", "Spec", "Tracker", "Left", "News"])
        #expect(work.tabs.tabs.map(\.folder) == [nil, "Projects / Docs", "Projects", nil, nil])
        // What Arc kept pinned stays pinned, in its folder; the rest are everyday tabs.
        #expect(work.tabs.tabs.map(\.isPinned) == [true, true, true, true, false])
        #expect(work.tabs.pinnedTabs.allSatisfy { $0.pinnedURL == $0.url })
        #expect(work.tabs.allFolders.map(\.name) == ["Projects", "Projects / Docs"])
        #expect(work.tabs.allFolders.allSatisfy { $0.isCollapsed })
        #expect(work.tabs.selected?.title == "News")
        #expect(work.library.favorites.map(\.title) == ["Calendar"])
        #expect(work.library.bookmarks.map(\.folder) == ["Bookmarks Bar"])
        #expect(work.sourceFolder == "Default")
        #expect(plan.profiles[1].sourceFolder == "Profile 1")
        #expect(plan.profiles[1].library.favorites.map(\.title) == ["Music"])
    }

    @Test func bookmarksAreFoundLikeHistory() throws {
        let plan = BrowserImport.plan(try browser(), now: now)
        let hosts = plan.profiles[0].history.entries.map(\.url.host)
        #expect(hosts == ["visited.example.com", "saved.example.com"])
        #expect(plan.profiles[1].history.entries.isEmpty)
    }

    @Test func spacesCanBecomeFoldersOfOneProfilePerArcProfile() throws {
        let plan = BrowserImport.plan(try browser(), spaces: .folders, now: now)
        #expect(plan.profiles.map(\.name) == ["Personal", "Side"])
        #expect(plan.profiles[0].tabs.tabs.map(\.folder) == ["Work", "Work / Projects / Docs", "Work / Projects", "Work", "Work"])
        #expect(plan.profiles[1].tabs.tabs.map(\.folder) == ["Space 1"])
    }

    @Test func chromeProfilesBecomeProfilesWithoutTabs() {
        let chrome = ImportedBrowser(source: .chrome, profiles: [ImportedProfile(folder: "Default", name: "Personal")])
        let plan = BrowserImport.plan(chrome, existingNames: ["Personal", "Personal (Google Chrome)"], now: now)
        #expect(plan.profiles.map(\.name) == ["Personal (Google Chrome) 2"])
        #expect(plan.isEmpty)
    }

    @Test func summaryCountsWithoutCookieValues() throws {
        let plan = BrowserImport.plan(try browser(), now: now)
        let summary = plan.summary(signInSites: 3)
        #expect(summary.contains("6 tabs"))
        #expect(summary.contains("sign-ins for 3 sites"))
        #expect(summary.hasPrefix("Imported from Arc into 2 profiles"))
    }

    @Test func untouchedProfileIsEmptyEverywhere() {
        #expect(BrowserImport.isUntouched(tabs: TabList(), library: ProfileLibrary(), history: BrowsingHistory()))
        let tabs = TabList(tabs: [Tab(url: URL(string: "https://a.example.com/"))])
        #expect(!BrowserImport.isUntouched(tabs: tabs, library: ProfileLibrary(), history: BrowsingHistory()))
    }
}

@Suite struct ImportedDataModelTests {
    let t0 = Date(timeIntervalSince1970: 1000)

    @Test func historyMergeAddsVisitsAndKeepsTheLatest() {
        let a = URL(string: "https://a.example.com/")!
        let b = URL(string: "https://b.example.com/")!
        var history = BrowsingHistory()
        history.record(a, title: "A", at: t0)
        history.merge([HistoryEntry(url: a, title: "A new", lastVisitedAt: t0.addingTimeInterval(10), visitCount: 2),
                       HistoryEntry(url: b, title: "B", lastVisitedAt: t0.addingTimeInterval(5)),
                       HistoryEntry(url: URL(string: "file:///etc/hosts")!, title: "", lastVisitedAt: t0)])
        #expect(history.entries.map(\.url) == [a, b])
        #expect(history.entries[0].visitCount == 3)
        #expect(history.entries[0].title == "A new")
    }

    @Test func historyMergeKeepsTheMostRecent() {
        var history = BrowsingHistory()
        let many = (0..<(BrowsingHistory.maxEntries + 5)).map {
            HistoryEntry(url: URL(string: "https://e.example.com/\($0)")!, title: "", lastVisitedAt: t0.addingTimeInterval(Double($0)))
        }
        history.merge(many)
        #expect(history.entries.count == BrowsingHistory.maxEntries)
        #expect(history.entries.first?.url.lastPathComponent == String(BrowsingHistory.maxEntries + 4))
    }

    @Test func bookmarksSkipDuplicatesAndSearch() {
        let url = URL(string: "https://pie.example.com/")!
        var library = ProfileLibrary()
        library.addBookmarks([Bookmark(url: url, title: "Pie", folder: "Recipes"),
                              Bookmark(url: url, title: "Pie again", folder: "Recipes"),
                              Bookmark(url: url, title: "Pie", folder: "Desserts")])
        #expect(library.bookmarks.count == 2)
        #expect(library.searchBookmarks("dessert").map(\.folder) == ["Desserts"])
        #expect(library.searchBookmarks("").count == 2)
    }

    @Test func libraryAndTabsReadFilesWithoutTheNewFields() throws {
        let library = try JSONDecoder().decode(ProfileLibrary.self, from: Data("{\"favorites\": []}".utf8))
        #expect(library.bookmarks.isEmpty)
        let json = "{\"id\": \"\(UUID().uuidString)\", \"title\": \"T\", \"lastActiveAt\": 0}"
        let tab = try JSONDecoder().decode(Tab.self, from: Data(json.utf8))
        #expect(tab.folder == nil)
        var withFolder = tab
        withFolder.folder = "Work"
        let roundTrip = try JSONDecoder().decode(Tab.self, from: JSONEncoder().encode(withFolder))
        #expect(roundTrip.folder == "Work")
    }

    /// Imports read the Keychain and other browsers' sign-ins: only the person may start one.
    @Test func importsAreForThePersonOnly() {
        for id in [CommandID.importSources, .importArc, .importArcFolders, .importChrome, .importSafari, .importFromBrowser] {
            #expect(CommandCatalog.builtIn.first { $0.id == id }?.availableToAgents == false)
        }
    }

    @Test func offerShowsFoundBrowsersUntilImportedOrDismissed() {
        let sources = [ImportSourceInfo(source: .arc, found: true, readable: true, spaces: 2),
                       ImportSourceInfo(source: .chrome, found: false, readable: false),
                       ImportSourceInfo(source: .safari, found: true, readable: false)]
        #expect(ImportOfferState().offer(from: sources).map(\.source) == [.arc, .safari])
        #expect(ImportOfferState(imported: [.arc]).offer(from: sources).map(\.source) == [.safari])
        #expect(ImportOfferState(dismissed: true).offer(from: sources).isEmpty)
    }
}
