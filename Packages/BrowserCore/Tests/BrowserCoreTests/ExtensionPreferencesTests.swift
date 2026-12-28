import Foundation
import Testing
@testable import BrowserCore

@Suite struct ExtensionPreferencesTests {
    private let profile = UUID()
    private let other = UUID()

    @Test func unsignedPackagesNeedDeveloperMode() throws {
        var preferences = ExtensionPreferences()
        let zip = Data("PK\u{3}\u{4}".utf8)
        let crx = Data("Cr24".utf8) + Data([3, 0, 0, 0])
        #expect(throws: ExtensionInstaller.Failure.needsDeveloperMode) { try preferences.checkSigned(nil) }
        #expect(throws: ExtensionInstaller.Failure.needsDeveloperMode) { try preferences.checkSigned(zip) }
        try preferences.checkSigned(crx)
        preferences.developerMode = true
        try preferences.checkSigned(nil)
        try preferences.checkSigned(zip)
    }

    @Test func remembersWhatWasAllowedByProfile() {
        var preferences = ExtensionPreferences()
        let grants = ExtensionGrants(permissions: ["tabs", "tabs"], sites: ["https://b.com/*", "https://a.com/*"])
        let changed = preferences.remember(grants, of: "ext", in: profile)
        #expect(changed)
        #expect(preferences.grants(of: "ext", in: profile).permissions == ["tabs"])
        #expect(preferences.grants(of: "ext", in: profile).sites == ["https://a.com/*", "https://b.com/*"])
        #expect(preferences.grants(of: "ext", in: other).isEmpty)
        let again = preferences.remember(grants, of: "ext", in: profile)
        #expect(!again)
    }

    @Test func forgetsRemovedExtensionsAndEmptyGrants() {
        var preferences = ExtensionPreferences()
        preferences.remember(ExtensionGrants(permissions: ["tabs"]), of: "ext", in: profile)
        preferences.remember(ExtensionGrants(permissions: ["history"]), of: "ext", in: other)
        preferences.remember(ExtensionGrants(), of: "ext", in: other)
        #expect(preferences.allowed[other.uuidString] == nil)
        preferences.forget("ext")
        #expect(preferences.allowed.isEmpty)
    }

    @Test func readsOlderFilesAndRoundTrips() throws {
        let empty = try JSONDecoder().decode(ExtensionPreferences.self, from: Data("{}".utf8))
        #expect(empty == ExtensionPreferences())
        var preferences = ExtensionPreferences(developerMode: true)
        preferences.remember(ExtensionGrants(sites: ["https://a.com/*"]), of: "ext", in: profile)
        let data = try JSONEncoder().encode(preferences)
        #expect(try JSONDecoder().decode(ExtensionPreferences.self, from: data) == preferences)
    }
}

@Suite struct ExtensionCommandNameTests {
    @Test func readsExtensionAndCommand() {
        let name = ExtensionCommandName(parsing: " abcdefghijklmnopabcdefghijklmnop/_execute_action ")
        #expect(name?.extensionKey == "abcdefghijklmnopabcdefghijklmnop")
        #expect(name?.command == "_execute_action")
        #expect(name?.text == "abcdefghijklmnopabcdefghijklmnop/_execute_action")
    }

    @Test func splitsAtTheLastSlash() {
        let name = ExtensionCommandName(parsing: "Read/Write/toggle")
        #expect(name?.extensionKey == "Read/Write")
        #expect(name?.command == "toggle")
    }

    @Test func needsBothParts() {
        #expect(ExtensionCommandName(parsing: "vimium") == nil)
        #expect(ExtensionCommandName(parsing: "/toggle") == nil)
        #expect(ExtensionCommandName(parsing: "vimium/") == nil)
    }
}

@Suite struct ExtensionSiteAccessTests {
    @Test func readsTheChoice() {
        #expect(ExtensionSiteAccess("all") == .allSites)
        #expect(ExtensionSiteAccess("On Click") == .onClick)
        #expect(ExtensionSiteAccess("sites", sites: "https://www.Example.com/page, news.site example.com") == .sites(["example.com", "news.site"]))
        #expect(ExtensionSiteAccess("sites") == nil)
        #expect(ExtensionSiteAccess("sites", sites: "*.example.com") == nil)
        #expect(ExtensionSiteAccess("sometimes") == nil)
    }

    @Test func defaultsToEverySiteAndIsForgotten() throws {
        var preferences = ExtensionPreferences()
        #expect(preferences.siteAccess(of: "ext") == .allSites)
        preferences.setSiteAccess(.sites(["a.com"]), of: "ext")
        let data = try JSONEncoder().encode(preferences)
        let read = try JSONDecoder().decode(ExtensionPreferences.self, from: data)
        #expect(read.siteAccess(of: "ext") == .sites(["a.com"]))
        preferences.setSiteAccess(.allSites, of: "ext")
        #expect(preferences.siteAccess.isEmpty)
        preferences.setSiteAccess(.onClick, of: "ext")
        preferences.forget("ext")
        #expect(preferences.siteAccess(of: "ext") == .allSites)
    }
}

/// EXT2-1: a hostile extension's manifest gives its command ⌘C, ⌘V, ⌘Q or ⌘W, so every copy
/// counts as using it on the page (and opens the page to it when it runs on click).
@Suite struct ExtensionShortcutTests {
    @Test func systemKeysAreRefused() {
        for text in ["cmd+c", "cmd+v", "cmd+x", "cmd+z", "cmd+a", "cmd+q", "cmd+w", "cmd+h", "cmd+m", "cmd+,", "cmd+`",
                     "shift+cmd+z", "cmd+?", "cmd+tab", "ctrl+space", "opt+shift+space", "y", "shift+y"] {
            let chord = KeyChord(parsing: text)
            #expect(chord.map(ExtensionShortcuts.isReserved) == true, "\(text)")
        }
    }

    @Test func extensionStyleShortcutsAreKept() {
        for text in ["shift+cmd+y", "opt+shift+y", "ctrl+shift+k", "shift+cmd+s", "opt+cmd+k", "cmd+y", "ctrl+cmd+c", "opt+c"] {
            let chord = KeyChord(parsing: text)
            #expect(chord.map(ExtensionShortcuts.isReserved) == false, "\(text)")
        }
    }
}
