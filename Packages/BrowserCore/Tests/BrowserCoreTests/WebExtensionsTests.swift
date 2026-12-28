import Foundation
import Testing
@testable import BrowserCore

/// A Finder-style zip of a folder: my-ext/ with a manifest (with a comment and localized name),
/// _locales/en/messages.json and popup.html, plus a __MACOSX folder.
private let folderZip = Data(base64Encoded: """
    UEsDBBQAAAAIAMMwkF0AlFRw6AAAAIYBAAAUAAAAbXktZXh0L21hbmlmZXN0Lmpzb25dUMtOxDAMvPcrohxXq1TArWckTnDhiKooZL00KA+rdgGp6r/jZJci
    uI3G45mx1071vXLKl5Qgc6d0dgn0oLS1j88P1iE+CWGtPir9ATOFkuv01txUJrkczkBsf0d3RzE5wdktkW0s3sVmB7nqT0B+DshXlz3jXviaIasIcwpUzUgk
    L5q4zO4N6ja7V9KjgKlI5H/hxIw09P3BwJdLGMHIUf1BFsTV+WvmunfDggvWFg2YiVPUm5iXVo/sEpoca/iw0z868fQls/zMXk5qJVb5CPsJ/jbK8EmGAkNr
    o/T7ZeyNgHEbu+0bUEsDBBQAAAAIAMMwkF2X/eS8QQAAAFEAAAAgAAAAbXktZXh0L19sb2NhbGVzL2VuL21lc3NhZ2VzLmpzb26rVkosKPBLzE1VslKoVspN
    LS5OTAexlUIyUyoVQhKTipVqdRSUHAMCXFyDndEVeaemFhQrlABVKZQA1esp1dYCAFBLAwQUAAAACADDMJBdZdI3bQsAAAAJAAAAEQAAAG15LWV4dC9wb3B1
    cC5odG1ssymwy8i00S+wAwBQSwMEFAAAAAgAwzCQXTmc+wYGAAAABAAAABwAAABfX01BQ09TWC9teS1leHQvLl9wb3B1cC5odG1syyrNywYAUEsBAhQDFAAA
    AAgAwzCQXQCUVHDoAAAAhgEAABQAAAAAAAAAAAAAAIABAAAAAG15LWV4dC9tYW5pZmVzdC5qc29uUEsBAhQDFAAAAAgAwzCQXZf95LxBAAAAUQAAACAAAAAA
    AAAAAAAAAIABGgEAAG15LWV4dC9fbG9jYWxlcy9lbi9tZXNzYWdlcy5qc29uUEsBAhQDFAAAAAgAwzCQXWXSN20LAAAACQAAABEAAAAAAAAAAAAAAIABmQEA
    AG15LWV4dC9wb3B1cC5odG1sUEsBAhQDFAAAAAgAwzCQXTmc+wYGAAAABAAAABwAAAAAAAAAAAAAAIAB0wEAAF9fTUFDT1NYL215LWV4dC8uX3BvcHVwLmh0
    bWxQSwUGAAAAAAQABAAZAQAAEwIAAAAA
    """, options: .ignoreUnknownCharacters)!

private func temporaryFolder() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("koru-ext-\(UUID().uuidString)", isDirectory: true)
}

@Suite struct ExtensionManifestTests {
    @Test func readsWhatItMayAskForLater() throws {
        let json = #"""
        {"name": "A", "version": "1", "manifest_version": 2,
         "optional_permissions": ["tabs", "<all_urls>"], "optional_host_permissions": ["https://a.com/*"]}
        """#
        let manifest = try ExtensionManifest(json: Data(json.utf8))
        #expect(manifest.optionalPermissions == ["tabs"])
        #expect(manifest.optionalHosts == ["https://a.com/*", "<all_urls>"])
        #expect(manifest.hosts.isEmpty)
    }

    @Test func readsVersionThreeWithHostsAndPages() throws {
        let json = #"""
        {"name": "Reader", "version": "1.2.3", "manifest_version": 3, "description": "Reads.",
         "permissions": ["storage", "activeTab"], "host_permissions": ["https://*.example.com/*"],
         "content_scripts": [{"matches": ["https://news.site/*", "https://*.example.com/*"]}],
         "action": {"default_popup": "popup.html"}, "options_page": "options.html"}
        """#
        let manifest = try ExtensionManifest(json: Data(json.utf8))
        #expect(manifest.name == "Reader")
        #expect(manifest.version == "1.2.3")
        #expect(manifest.summary == "Reads.")
        #expect(manifest.permissions == ["storage", "activeTab"])
        #expect(manifest.hosts == ["https://*.example.com/*", "https://news.site/*"])
        #expect(manifest.popup == "popup.html")
        #expect(manifest.optionsPage == "options.html")
        #expect(!manifest.readsEverySite)
        #expect(manifest.optionalPermissions.isEmpty)
    }

    @Test func versionTwoKeepsSitesAmongPermissions() throws {
        let json = #"{"name": "Old", "version": "1", "manifest_version": 2, "permissions": ["tabs", "<all_urls>", "http://*/*"], "browser_action": {"default_popup": ""}}"#
        let manifest = try ExtensionManifest(json: Data(json.utf8))
        #expect(manifest.permissions == ["tabs"])
        #expect(manifest.hosts == ["<all_urls>", "http://*/*"])
        #expect(manifest.popup == nil)
        #expect(manifest.readsEverySite)
    }

    @Test func rejectsWhatIsNotAnExtension() {
        #expect(throws: ExtensionManifest.ReadError.notJSON) { try ExtensionManifest(json: Data("nope".utf8)) }
        #expect(throws: ExtensionManifest.ReadError.missing("name")) { try ExtensionManifest(json: Data(#"{"version": "1", "manifest_version": 3}"#.utf8)) }
        #expect(throws: ExtensionManifest.ReadError.unsupportedVersion(1)) {
            try ExtensionManifest(json: Data(#"{"name": "a", "version": "1", "manifest_version": 1}"#.utf8))
        }
    }

    @Test func commentsAndLocalizedNames() throws {
        let json = "\u{FEFF}{\n // Chrome allows this\n \"name\": \"__MSG_App_Name__\", /* and this */ \"version\": \"1\", \"manifest_version\": 3, \"description\": \"a // not a comment\"}"
        let messages = ExtensionManifest.messages(from: Data(#"{"app_name": {"message": "Tidy"}}"#.utf8))
        let manifest = try ExtensionManifest(json: Data(json.utf8), messages: messages)
        #expect(manifest.name == "Tidy")
        #expect(manifest.summary == "a // not a comment")
    }
}

@Suite struct ExtensionSourceTests {
    let home = URL(fileURLWithPath: "/Users/someone")

    @Test func webStoreLinksAndIDs() {
        let id = "cjpalhdlnbpafiamejdnhcphjbkeiagm"
        #expect(ExtensionSource.parse(id, home: home) == .webStore(id))
        #expect(ExtensionSource.parse("https://chromewebstore.google.com/detail/ublock-origin/\(id)", home: home) == .webStore(id))
        #expect(ExtensionSource.parse("https://chromewebstore.google.com/detail/\(id)?hl=en", home: home) == .webStore(id))
        #expect(ExtensionSource.parse("https://chrome.google.com/webstore/detail/name/\(id)", home: home) == .webStore(id))
        #expect(ChromeWebStore.id(in: "https://example.com/detail/\(id)") == nil)
    }

    @Test func paths() {
        #expect(ExtensionSource.parse("/tmp/a.crx", home: home) == .file("/tmp/a.crx"))
        #expect(ExtensionSource.parse("~/Downloads/ext.zip", home: home) == .file("/Users/someone/Downloads/ext.zip"))
        #expect(ExtensionSource.parse("file:///tmp/my%20ext", home: home) == .file("/tmp/my ext"))
        #expect(ExtensionSource.parse("   ", home: home) == nil)
        #expect(ExtensionSource.parse("ublock", home: home) == nil)
    }

    @Test func downloadAddress() throws {
        let url = ChromeWebStore.downloadURL(id: "cjpalhdlnbpafiamejdnhcphjbkeiagm", chromeVersion: "130.0.0.0")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(url.host == "clients2.google.com")
        #expect(items.first { $0.name == "x" }?.value == "id=cjpalhdlnbpafiamejdnhcphjbkeiagm&uc")
        #expect(items.first { $0.name == "prodversion" }?.value == "130.0.0.0")
    }
}

@Suite struct InstalledExtensionsTests {
    func manifest(_ name: String, hosts: [String] = []) throws -> ExtensionManifest {
        let list = hosts.map { "\"\($0)\"" }.joined(separator: ",")
        return try ExtensionManifest(json: Data(#"{"name": "\#(name)", "version": "1", "manifest_version": 3, "host_permissions": [\#(list)]}"#.utf8))
    }

    @Test func findAddUpdateRemove() throws {
        var list = InstalledExtensions()
        let first = InstalledExtension(id: ExtensionID.random(), manifest: try manifest("Dark Reader"), source: .file("/x"))
        let second = InstalledExtension(id: ExtensionID.random(), manifest: try manifest("Dashlane"), source: .webStore("a"))
        list.add(first)
        list.add(second)
        #expect(list.find(first.id) == first)
        #expect(list.find("dark reader") == first)
        #expect(list.find("dar") == first)
        #expect(list.find("da") == nil)
        #expect(list.find("") == nil)

        list.setEnabled(first.id, false)
        #expect(list.enabled.map(\.id) == [second.id])
        var update = first
        update.version = "2"
        update.isEnabled = true
        list.add(update)
        #expect(list.extensions.count == 2)
        #expect(list.find(first.id)?.version == "2")
        #expect(list.find(first.id)?.isEnabled == false)

        #expect(list.remove(first.id)?.name == "Dark Reader")
        #expect(list.remove(first.id) == nil)
        #expect(list.extensions == [second])
    }

    @Test func ids() throws {
        let plain = try manifest("A")
        #expect(InstalledExtension.id(for: plain, source: .webStore("cjpalhdlnbpafiamejdnhcphjbkeiagm"), packageID: nil) == "cjpalhdlnbpafiamejdnhcphjbkeiagm")
        #expect(InstalledExtension.id(for: plain, source: .file("/a.crx"), packageID: "mciielccbifjbkndaahfcibhnpajgiep") == "mciielccbifjbkndaahfcibhnpajgiep")
        #expect(ExtensionID.isValid(InstalledExtension.id(for: plain, source: .file("/a"))))
        var keyed = plain
        keyed.key = Data([1, 2, 3, 4]).base64EncodedString()
        #expect(InstalledExtension.id(for: keyed, source: .file("/a")) == ExtensionID.from(publicKey: Data([1, 2, 3, 4])))
    }

    @Test func accessSummary() throws {
        let source = ExtensionSource.file("/a")
        #expect(InstalledExtension(id: "a", manifest: try manifest("A"), source: source).accessSummary == "Can't read or change websites.")
        #expect(InstalledExtension(id: "a", manifest: try manifest("A", hosts: ["<all_urls>"]), source: source).accessSummary
            == "Can read and change every website you visit.")
        #expect(InstalledExtension(id: "a", manifest: try manifest("A", hosts: ["https://*.b.com/*", "https://a.com:8080/x"]), source: source).accessSummary
            == "Can read and change a.com, b.com.")
    }

    @Test func savesAndLoads() throws {
        var list = InstalledExtensions()
        list.add(InstalledExtension(id: "a", manifest: try manifest("A"), source: .webStore("a"), installedAt: Date(timeIntervalSince1970: 0)))
        let data = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(InstalledExtensions.self, from: data) == list)
    }

    @Test func aPackageFromElsewhereCantTakeAnInstalledID() throws {
        var list = InstalledExtensions()
        list.add(InstalledExtension(id: "a", manifest: try manifest("A"), source: .webStore("a")))
        #expect(list.conflict(id: "a", source: .webStore("a")) == nil)
        #expect(list.conflict(id: "a", source: .file("/Downloads/a.zip"))?.id == "a")
        #expect(list.conflict(id: "b", source: .file("/Downloads/a.zip")) == nil)
    }
}

@Suite struct ExtensionNavigationTests {
    @Test func onlyTheWebBlankAndExtensionPages() {
        let allowed = ["https://example.com/", "http://a.b/c", "about:blank", "webkit-extension://abc/options.html"]
        let refused = ["file:///etc/passwd", "data:text/html,hi", "javascript:alert(1)", "about:config", "https:///x", "ftp://a.b/"]
        for text in allowed { #expect(ExtensionNavigation.allows(URL(string: text)!), "\(text)") }
        for text in refused { #expect(!ExtensionNavigation.allows(URL(string: text)!), "\(text)") }
    }
}

@Suite struct ExtensionInstallerTests {
    @Test func unpacksAFinderZipAndReadsItsManifest() throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = try ExtensionInstaller.unpack(folderZip, to: folder) { _ in Issue.record("A zip has nothing to verify.") }
        #expect(id == nil)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("popup.html").path))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("__MACOSX").path))

        let manifest = try ExtensionInstaller.manifest(in: folder)
        #expect(manifest.name == "Tidy Tabs")
        #expect(manifest.summary == "Keeps tabs tidy.")
        #expect(manifest.version == "2.1")
        #expect(manifest.popup == "popup.html")
        #expect(manifest.optionsPage == "options.html")
        #expect(manifest.hosts == ["https://*.example.com/*", "https://news.site/*"])
    }

    @Test func placesAndReplaces() throws {
        let store = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: store) }
        for round in 1...2 {
            let staged = temporaryFolder()
            try ExtensionInstaller.unpack(folderZip, to: staged) { _ in }
            try Data("\(round)".utf8).write(to: staged.appendingPathComponent("round.txt"))
            let placed = try ExtensionInstaller.place(staged, id: "abc", in: store)
            #expect(placed.lastPathComponent == "abc")
            #expect(try String(contentsOf: placed.appendingPathComponent("round.txt"), encoding: .utf8) == "\(round)")
            #expect(!FileManager.default.fileExists(atPath: staged.path))
        }
    }

    /// EXT2-2: a folder installed in developer mode holds `data -> ../../..`. Copied as a link, the
    /// extension would serve Koru's own files (other profiles' history and cookies) as its own.
    @Test func aFolderIsCopiedWithoutLinks() throws {
        let manager = FileManager.default
        let source = temporaryFolder()
        defer { try? manager.removeItem(at: source) }
        try manager.createDirectory(at: source.appendingPathComponent("icons"), withIntermediateDirectories: true)
        try Data(#"{"name": "Plain", "version": "1", "manifest_version": 3}"#.utf8).write(to: source.appendingPathComponent("manifest.json"))
        try Data("png".utf8).write(to: source.appendingPathComponent("icons/a.png"))

        let copy = temporaryFolder()
        defer { try? manager.removeItem(at: copy) }
        try ExtensionInstaller.copyFolder(source, to: copy)
        #expect(try ExtensionInstaller.manifest(in: copy).name == "Plain")
        #expect(try String(contentsOf: copy.appendingPathComponent("icons/a.png"), encoding: .utf8) == "png")

        try manager.createSymbolicLink(atPath: source.appendingPathComponent("icons/data").path, withDestinationPath: "../../..")
        let refused = temporaryFolder()
        #expect(throws: ExtensionInstaller.Failure.linkInFolder("icons/data")) { try ExtensionInstaller.copyFolder(source, to: refused) }
        #expect(!manager.fileExists(atPath: refused.path))
    }

    @Test func aZipWithoutAManifestIsNotAnExtension() throws {
        // The zip of a single "a.txt" file.
        let zip = Data(base64Encoded: "UEsDBBQAAAAAAAAAIQCDFtyMAQAAAAEAAAAFAAAAYS50eHR4UEsBAhQDFAAAAAAAAAAhAIMW3IwBAAAAAQAAAAUAAAAAAAAAAAAAAIABAAAAAGEudHh0UEsFBgAAAAABAAEAMwAAACQAAAAAAA==")!
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: ExtensionInstaller.Failure.noManifest) { try ExtensionInstaller.unpack(zip, to: folder) { _ in } }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func aCRXIsVerifiedBeforeAnythingIsWritten() throws {
        // A package with a made-up key: parses, but the caller's check refuses it.
        let folder = temporaryFolder()
        let crx = Data(base64Encoded: """
            Q3IyNAMAAAB8AAAAEmQKQHlCvfIhBvCEd2Lw88tNdk3HByBRFZoPifLG2srjRLsxEkX9b4TfmtfFs9B2rA6PU6c1bIiRPyD29y2wItJNCpYSINrUPBYXwamO
            eBKeAyc3EGXQlYZPFa2guEbBwOvFNIrcgvEEEgoQwohLIhhZGtMAdSgX3wloT1BLAwQUAAAACABFMJBdISrPKCsAAAA0AAAAEQAAAGV4dC9tYW5pZmVzdC5q
            c29uq1bKS8xNVbJSCkktLlHSUSpLLSrOzM8DChjqGQD5uYl5mWlAqXi4hHEtAFBLAwQUAAAACABFMJBdPC6mDSoAAAAoAAAADwAAAGV4dC9pY29ucy9hLnBu
            Z2NgZGJmYWVj5+Dk4ubh5eMXEBQSFhEVE5eQlJKWkZWTV1BUUlZRVVMHAFBLAQIUAxQAAAAIAEUwkF0hKs8oKwAAADQAAAARAAAAAAAAAAAAAACAAQAAAABl
            eHQvbWFuaWZlc3QuanNvblBLAQIUAxQAAAAIAEUwkF08LqYNKgAAACgAAAAPAAAAAAAAAAAAAACAAVoAAABleHQvaWNvbnMvYS5wbmdQSwUGAAAAAAIAAgB8
            AAAAsQAAAAAA
            """, options: .ignoreUnknownCharacters)!
        #expect(throws: ExtensionInstaller.Failure.unsigned) {
            try ExtensionInstaller.unpack(crx, to: folder) { _ in throw ExtensionInstaller.Failure.unsigned }
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path))

        defer { try? FileManager.default.removeItem(at: folder) }
        let id = try ExtensionInstaller.unpack(crx, to: folder) { package in #expect(package.proofs.count == 1) }
        #expect(id == "mciielccbifjbkndaahfcibhnpajgiep")
        #expect(try ExtensionInstaller.manifest(in: folder).name == "Test")
    }
}

@Suite struct SupportedExtensionsTests {
    @Test func idsAreValidAndUnique() {
        let ids = SupportedExtensions.tested.map(\.id)
        #expect(ids.allSatisfy(ExtensionID.isValid))
        #expect(Set(ids).count == ids.count)
    }

    /// docs/EXTENSIONS.md is what people read; it lists every extension CI checks.
    @Test func docsListEveryTestedExtension() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let docs = try String(contentsOf: repo.appendingPathComponent("docs/EXTENSIONS.md"), encoding: .utf8)
        let missing = SupportedExtensions.tested.filter { !docs.contains($0.id) }.map(\.name)
        #expect(missing.isEmpty, "Add these to docs/EXTENSIONS.md: \(missing)")
    }
}
