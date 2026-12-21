import Foundation
import Testing
@testable import BrowserCore

extension FuzzTests {
    /// Firefox's, Zen's, Orion's and Arc's files (imports added in December 2026), and ⌘T's
    /// address completion. Another app can write the files; any page can put a host in history.
    @Suite struct FuzzBrowserFilesTests {
        static func checkPages(_ pages: [ImportedPage], _ check: FuzzCheck) {
            for page in pages {
                let scheme = page.url.scheme?.lowercased()
                check.require((scheme == "http" || scheme == "https") && page.url.host?.isEmpty == false, "imported \(page.url.absoluteString)")
                check.require(page.folder.count <= SafariData.maxFolderDepth + 1, "\(page.folder.count) folders deep")
            }
        }

        @Test func firefoxProfilesStayInTheDataFolder() {
            let corpus = ["[Profile0]\nPath=../../.ssh\n", "[Profile0]\nPath=/etc\nIsRelative=1\n", "[Profile0]\nPath=Profiles/../../x\n",
                          "[Profile0]\nPath=Profiles//x\n", "[Profile0]\nPath=\n", "[Install1]\nDefault=..\n[Profile0]\nPath=..\nName=default\n"]
            Fuzz.run("Firefox profiles.ini", corpus: corpus, generate: { gen -> String in
                var text = ""
                for index in 0..<gen.int(0...4) {
                    let path = gen.pick(["Profiles/abc.default-release", "..", "../x", "/tmp/x", "Profiles/../..", "a/./b", gen.word(), gen.text(parts: 0...2)])
                    text += "[\(gen.pick(["Profile", "Install", "General"]))\(index)]\nName=\(gen.pick(["default", "default-release", gen.word()]))\n"
                    text += "Path=\(path)\nIsRelative=\(gen.pick(["0", "1", ""]))\nDefault=\(gen.pick(["1", path]))\n"
                }
                return gen.chance(30) ? gen.mutate(text) : text
            }, check: { text, check in
                for profile in FirefoxData.profiles(ini: text, browserName: "Firefox") {
                    let parts = profile.folder.split(separator: "/", omittingEmptySubsequences: false)
                    check.require(!profile.folder.hasPrefix("/") && !parts.contains("..") && !parts.contains(".") && !parts.contains(""),
                                  "profile folder \(profile.folder)")
                }
            })
        }

        @Test func firefoxBookmarksGiveOnlyWebPages() {
            Fuzz.run("Firefox bookmark rows", generate: { gen -> [FirefoxData.BookmarkRow] in
                let count = gen.chance(5) ? 3000 : gen.int(0...30)
                let chain = count > 30
                return (0..<count).map { index in
                    let id = Int64(index + 2)
                    // A long chain of folders, each the parent of the next, with a bookmark at the end.
                    let parent: Int64 = chain ? (index == 0 ? 1 : id - 1) : Int64(gen.int(0...count + 2))
                    let isFolder = chain ? index < count - 1 : gen.chance(30)
                    return FirefoxData.BookmarkRow(id: id, parent: parent, title: gen.pick(["toolbar", "tags", "menu", gen.word()]),
                                                   url: isFolder ? nil : gen.urlString(), position: Int64(gen.int(-2...5)),
                                                   dateAdded: Int64(gen.pick([0, -1, Int.max, 1_700_000_000_000_000])))
                }
            }, check: { rows, check in
                Self.checkPages(FirefoxData.bookmarks(rows), check)
            })
        }

        static func orionItems(_ gen: inout FuzzGen) -> [[String: Any]] {
            let count = gen.chance(5) ? 3000 : gen.int(0...20)
            let chain = count > 20
            return (0..<count).map { index in
                var item: [String: Any] = ["id": String(index), "title": gen.text(parts: 0...2)]
                if chain {
                    if index > 0 { item["parentId"] = String(index - 1) }
                    if index == count - 1 { item["url"] = "https://example.com/deep" }
                } else {
                    let parent: Any = gen.chance(50) ? String(gen.int(0...count)) as Any : gen.int(0...count) as Any
                    item[gen.pick(["parentId", "parentID", "parent"])] = parent
                    item[gen.pick(["index", "position", "order"])] = gen.pick([0, -1, Int.max, 3]) as Any
                    if gen.chance(70) { item["url"] = gen.chance(80) ? gen.urlString() as Any : ["relative": gen.urlString()] as Any }
                }
                return item
            }
        }

        @Test func orionBookmarksGiveOnlyWebPages() {
            Fuzz.run("Orion favourites.plist", generate: { gen -> Data in
                let items = Self.orionItems(&gen)
                let root: Any = gen.chance(50) ? items as Any
                    : Dictionary(items.enumerated().map { ("k\($0.offset)", $0.element as Any) }, uniquingKeysWith: { a, _ in a }) as Any
                let data = (try? PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)) ?? Data()
                return gen.chance(20) ? Data(gen.mutate(Array(data))) : data
            }, check: { data, check in
                Self.checkPages((try? OrionData.bookmarks(plist: data)) ?? [], check)
                Self.checkPages((try? OrionData.readingList(plist: data)) ?? [], check)
            })
        }

        @Test func arcSidebarGivesOnlyWebPagesAndPlainFolders() {
            Fuzz.run("Arc StorableSidebar.json", generate: { gen -> Data in
                var items: [Any] = []
                let count = gen.int(0...25)
                for index in 0..<count {
                    var data: [String: Any] = [:]
                    switch gen.int(0...3) {
                    case 0: data["tab"] = ["savedURL": gen.urlString(), "savedTitle": gen.text(parts: 0...2)]
                    case 1: data["list"] = [String: Any]()
                    case 2: data["splitView"] = [String: Any]()
                    default: break
                    }
                    let children = (0..<gen.int(0...3)).map { _ in "i\(gen.int(0...count))" }
                    let item: [String: Any] = ["id": "i\(index)", "parentID": "i\(gen.int(0...count))", "childrenIds": children,
                                               "title": gen.text(parts: 0...1), "data": data]
                    items.append("i\(index)")
                    items.append(item)
                }
                let folder = gen.pick(["Profile 1", "..", "../../x", "a/b", gen.word()])
                let custom: [String: Any] = ["_0": ["directoryBasename": folder]]
                let profile: [String: Any] = gen.chance(50) ? ["default": true] : ["custom": custom]
                let space: [String: Any] = ["id": "s", "title": gen.text(parts: 0...1), "profile": profile,
                                            "containerIDs": ["pinned", "i\(gen.int(0...count))", "unpinned", "i\(gen.int(0...count))"]]
                let spaces: [Any] = ["s", space]
                let container: [String: Any] = ["spaces": spaces, "items": items, "topAppsContainerIDs": ["default", "i0"]]
                let containers: [Any] = [["global": [String: Any]()] as [String: Any], container]
                let root: [String: Any] = ["sidebar": ["containers": containers] as [String: Any]]
                let json = (try? JSONSerialization.data(withJSONObject: root)) ?? Data()
                return gen.chance(30) ? Data(gen.mutate(Array(json))) : json
            }, check: { data, check in
                guard let contents = try? ArcSidebar.parse(data) else { return }
                for space in contents.spaces {
                    check.require(ChromiumData.isProfileFolder(space.profileFolder), "profile folder \(space.profileFolder)")
                    Self.checkPages(space.pinned + space.open, check)
                }
                for (folder, pages) in contents.favorites {
                    check.require(ChromiumData.isProfileFolder(folder), "favorites folder \(folder)")
                    Self.checkPages(pages, check)
                }
            })
        }

        /// NAV3-1: a whole host typed in ⌘T only ever completes to itself with a port, or to its
        /// country's site; never to a longer host a page got into the history.
        @Test func completionNeverTurnsAWholeHostIntoAnother() {
            Fuzz.run("Address completion", generate: { gen -> (history: [String], typed: String) in
                let base = gen.pick(["github.com", "paypal.com", "google.com", "bbc.co", "127.0.0.1", "10.0.0.1"])
                let history = (0..<gen.int(1...5)).map { _ in
                    "https://" + base + gen.pick([".attacker.example", ".ar", ".uk", "1", ":8443", "x.example", "", ".com.ar", ".a", "-login.example", "pany"]) + "/"
                }
                return (history, gen.chance(80) ? base : String(base.prefix(gen.int(1...base.count))))
            }, check: { input, check in
                let entries = input.history.compactMap(URL.init(string:)).map { HistoryEntry(url: $0, title: "", lastVisitedAt: .distantPast, visitCount: 1) }
                guard let filled = AddressCompletion(history: entries).completion(for: input.typed) else { return }
                check.require(filled.hasPrefix(input.typed), "\(input.typed) became \(filled)")
                let wholeHost = ["github.com", "paypal.com", "google.com", "127.0.0.1", "10.0.0.1"].contains(input.typed)
                guard wholeHost else { return }
                let tail = filled.dropFirst(input.typed.count)
                let country = tail.count == 3 && tail.first == "." && tail.dropFirst().allSatisfy(\.isLetter) && !input.typed.first!.isNumber
                check.require(tail.first == ":" || country, "\(input.typed) became \(filled)")
            })
        }
    }
}
