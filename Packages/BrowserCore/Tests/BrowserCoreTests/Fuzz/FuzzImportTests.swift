import Foundation
import Testing
@testable import BrowserCore

extension FuzzTests {
    /// Files from other browsers. They're the user's, but another app can write them.
    @Suite struct FuzzImportTests {
        static func littleEndian(_ value: Int) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } }
        static func bigEndian(_ value: Int) -> [UInt8] { littleEndian(value).reversed() }

        /// A `Cookies.binarycookies` file, and how many cookies it holds; nil once mutated.
        static func binaryCookies(_ gen: inout FuzzGen) -> (data: Data, cookies: Int?) {
            var pages: [[UInt8]] = []
            var total = 0
            for _ in 0..<gen.int(0...3) {
                var records: [[UInt8]] = []
                for _ in 0..<gen.int(0...3) {
                    var record = [UInt8](repeating: 0, count: 56)
                    var strings: [UInt8] = []
                    for field in 0..<4 {
                        record.replaceSubrange((16 + field * 4)..<(20 + field * 4), with: littleEndian(56 + strings.count))
                        strings += Array(gen.text(parts: 0...2).utf8.filter { $0 != 0 }) + [0]
                    }
                    let expiries: [Double] = [0, 7e8, -1, .infinity, .nan, 1e300]
                    let expiry = gen.pick(expiries).bitPattern
                    record.replaceSubrange(40..<48, with: (0..<8).map { UInt8(truncatingIfNeeded: expiry >> ($0 * 8)) })
                    record.replaceSubrange(8..<12, with: littleEndian(gen.int(0...5)))
                    record += strings
                    record.replaceSubrange(0..<4, with: littleEndian(record.count))
                    records.append(record)
                }
                total += records.count
                var page: [UInt8] = [0, 0, 1, 0] + littleEndian(records.count)
                var offset = 8 + records.count * 4 + 4
                for record in records {
                    page += littleEndian(offset)
                    offset += record.count
                }
                page += [0, 0, 0, 0] + records.flatMap { $0 }
                pages.append(page)
            }
            var file = Array("cook".utf8) + bigEndian(pages.count)
            for page in pages { file += bigEndian(page.count) }
            file += pages.flatMap { $0 } + bigEndian(0x0717_2005)
            guard gen.chance(50) else { return (Data(file), total) }
            return (Data(gen.mutate(file)), nil)
        }

        @Test func safariCookieFilesNeverReadPastTheirEnd() {
            let corpus: [(data: Data, cookies: Int?)] = [
                (Data("cook".utf8) + Data(Self.bigEndian(0x7FFF_FFFF)), nil), (Data("cook".utf8) + Data(Self.bigEndian(1)) + Data(Self.bigEndian(-1)), nil),
                (Data("cook".utf8), nil), (Data(), nil), (Data("cook".utf8) + Data(Self.bigEndian(1)) + Data(Self.bigEndian(16)) + Data([0, 0, 1, 0, 255, 255, 255, 127]), nil),
            ]
            Fuzz.run("SafariData.cookies", corpus: corpus, generate: Self.binaryCookies) { input, check in
                guard let cookies = try? SafariData.cookies(binaryCookies: input.data) else {
                    check.require(input.cookies == nil, "a file it wrote itself didn't read")
                    return
                }
                if let expected = input.cookies { check.require(cookies.count == expected, "\(cookies.count) cookies of \(expected)") }
                for cookie in cookies {
                    check.require(![cookie.domain, cookie.name, cookie.path, cookie.value].contains { $0.contains("\0") }, "NUL in a cookie")
                    check.require(cookie.expires.map { $0.timeIntervalSinceReferenceDate.isFinite && $0.timeIntervalSinceReferenceDate > 0 } ?? true, "expiry \(String(describing: cookie.expires))")
                }
            }
        }

        static func safariFolder(_ gen: inout FuzzGen, depth: Int) -> [String: Any] {
            var children: [Any] = []
            let deep = depth < 100 && gen.chance(depth == 0 ? 15 : 0)
            for _ in 0..<(deep ? 0 : gen.int(0...4)) {
                if depth < 4, gen.chance(30) {
                    children.append(safariFolder(&gen, depth: depth + 1))
                } else {
                    let leaf: [String: Any] = [
                        "WebBookmarkType": gen.pick(["WebBookmarkTypeLeaf", "WebBookmarkTypeLeaf", "WebBookmarkTypeProxy", "x"]),
                        "URLString": gen.urlString(), "URIDictionary": ["title": gen.text(parts: 0...2)], "ReadingList": ["DateAdded": Date(timeIntervalSince1970: 0)],
                    ]
                    if gen.chance(90) { children.append(leaf) } else { children.append(gen.text(parts: 0...1)) }
                }
            }
            if deep {
                // A chain far past the depth Koru reads, with a bookmark at the bottom.
                var node: [String: Any] = ["WebBookmarkType": "WebBookmarkTypeLeaf", "URLString": "https://example.com/deep"]
                for _ in 0..<200 { node = ["WebBookmarkType": "WebBookmarkTypeList", "Title": "x", "Children": [node]] }
                children.append(node)
            }
            return ["WebBookmarkType": "WebBookmarkTypeList", "Title": gen.pick(["BookmarksBar", "com.apple.ReadingList", "", gen.word()]), "Children": children]
        }

        static func chromiumNode(_ gen: inout FuzzGen, depth: Int) -> [String: Any] {
            guard depth < 90, gen.chance(depth < 3 ? 40 : 97) else {
                return ["type": gen.pick(["url", "url", "folder", "x"]), "name": gen.text(parts: 0...2), "url": gen.urlString(),
                        "date_added": gen.pick(["13300000000000000", "-1", "9223372036854775807", "x", ""])]
            }
            var children: [Any] = []
            for _ in 0..<(depth < 3 ? gen.int(0...3) : 1) { children.append(chromiumNode(&gen, depth: depth + 1)) }
            return ["type": "folder", "name": gen.word(), "children": children]
        }

        static func checkPages(_ pages: [ImportedPage], _ check: FuzzCheck) {
            for page in pages {
                let scheme = page.url.scheme?.lowercased()
                check.require((scheme == "http" || scheme == "https") && page.url.host?.isEmpty == false, "imported \(page.url.absoluteString)")
                check.require(page.folder.count <= SafariData.maxFolderDepth + 1, "\(page.folder.count) folders deep")
            }
        }

        static func safariPlist(_ gen: inout FuzzGen, format: PropertyListSerialization.PropertyListFormat) -> Data {
            let data = (try? PropertyListSerialization.data(fromPropertyList: safariFolder(&gen, depth: 0), format: format, options: 0)) ?? Data()
            return gen.chance(30) ? Data(gen.mutate(Array(data))) : data
        }

        @Test func safariXMLBookmarksGiveOnlyWebPages() {
            Fuzz.run("Safari XML bookmarks", generate: { gen in Self.safariPlist(&gen, format: .xml) }, check: { data, check in
                Self.checkPages((try? SafariData.bookmarks(plist: data)) ?? [], check)
            })
        }

        /// Broken binary plists corrupt the heap of swift-corelibs-foundation's reader (a Linux-only crash
        /// in Foundation, not in Koru), so they're fuzzed where the app reads them: Apple's CoreFoundation.
        @Test(.enabled(if: Fuzz.isDarwin)) func safariBinaryBookmarksGiveOnlyWebPages() {
            Fuzz.run("Safari binary bookmarks", generate: { gen in Self.safariPlist(&gen, format: .binary) }, check: { data, check in
                Self.checkPages((try? SafariData.bookmarks(plist: data)) ?? [], check)
            })
        }

        @Test func chromiumBookmarksGiveOnlyWebPages() {
            Fuzz.run("Chromium bookmarks", generate: { gen -> Data in
                let roots: [String: Any] = ["bookmark_bar": Self.chromiumNode(&gen, depth: 0), "other": Self.chromiumNode(&gen, depth: 0), "synced": gen.word()]
                let data = (try? JSONSerialization.data(withJSONObject: ["roots": roots])) ?? Data()
                return gen.chance(30) ? Data(gen.mutate(Array(data))) : data
            }, check: { data, check in
                Self.checkPages((try? ChromiumData.bookmarks(data)) ?? [], check)
            })
        }

        @Test func chromiumProfilesHaveNames() {
            Fuzz.run("Chromium profiles", generate: { gen -> Data in
                let state = #"{"profile":{"profiles_order":["Default","Profile 9",7],"info_cache":{"Default":{"name":""},"Profile 1":{"name":\#(gen.jsonScalar())}}}}"#
                return Data((gen.chance(30) ? gen.mutate(state) : state).utf8)
            }, check: { data, check in
                if let profiles = try? ChromiumData.profiles(localState: data) {
                    check.require(profiles.allSatisfy { !$0.name.isEmpty || $0.folder.isEmpty }, "a profile without a name")
                }
            })
        }

        struct Row {
            var url: String
            var count: Int
            var time: Int64
            var seconds: Double
            var bytes: [UInt8]
        }

        @Test func historyAndCookieRowsStayInRange() {
            let times: [Int64] = [0, -1, 1, Int64.max, Int64.min, 13_300_000_000_000_000]
            let seconds: [Double] = [0, -1, .nan, .infinity, -.infinity, 1e300, 7e8]
            Fuzz.run("History and cookie rows", generate: { gen -> Row in
                let bytes = gen.pick([Array("v10".utf8), Array("v11".utf8), Array("v1".utf8), []]) + gen.bytes(gen.int(0...40))
                return Row(url: gen.urlString(), count: gen.pick([0, -1, Int.min, Int.max, 3]), time: gen.pick(times), seconds: gen.pick(seconds), bytes: bytes)
            }, check: { row, check in
                let entries = [
                    ChromiumData.historyEntry(url: row.url, title: nil, visitCount: row.count, lastVisitTime: row.time),
                    SafariData.historyEntry(url: row.url, title: row.url, visitCount: row.count, lastVisit: row.seconds),
                ]
                for case let entry? in entries {
                    check.require(["http", "https"].contains(entry.url.scheme?.lowercased() ?? "") && entry.visitCount >= 1, "history row \(entry)")
                }
                let encrypted = Data(row.bytes)
                if let ciphertext = ChromiumData.ciphertext(encrypted) {
                    check.require(ciphertext.count == encrypted.count - 3 && row.bytes.starts(with: Array("v1".utf8)), "ciphertext of \(row.bytes)")
                }
                _ = ChromiumData.cookieValue(plain: "", decrypted: encrypted, databaseVersion: ChromiumData.domainHashVersion)
                _ = ChromiumData.cookie(host: row.url, name: row.url, value: "", expiresUTC: row.time, isPersistent: true, sameSite: row.count)
            })
        }
    }
}
