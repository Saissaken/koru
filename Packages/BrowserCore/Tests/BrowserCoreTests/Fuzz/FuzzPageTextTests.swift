import Foundation
import Testing
@testable import BrowserCore

extension FuzzTests {
    /// Text a website or server writes that Koru turns into file names, pages, keys and summaries.
    @Suite struct FuzzPageTextTests {
        @Test func downloadNamesCantEscapeOrHide() {
            Fuzz.run("DownloadNaming", corpus: FuzzCorpus.strings, generate: { gen -> String in
                let name = gen.text(parts: 1...6)
                return gen.chance(30) ? name + "." + gen.pick(["pdf", "tar.gz", "exe", String(repeating: "x", count: 250), "\u{202E}fdp"]) : name
            }, check: { suggested, check in
                let name = DownloadNaming.sanitized(suggested)
                let hidden = name.unicodeScalars.filter { [.control, .format].contains($0.properties.generalCategory) }
                check.require(!name.isEmpty && !name.contains("/") && !name.contains("\\") && !name.contains(":"), "unsafe name \(name.debugDescription)")
                check.require(!name.hasPrefix(".") && name == name.trimmingCharacters(in: .whitespacesAndNewlines), "hidden or padded name \(name.debugDescription)")
                check.require(hidden.isEmpty, "control or bidi characters \(hidden.map { String($0.value, radix: 16) })")
                check.require(name.count <= 200 && name.utf8.count <= DownloadNaming.maxNameBytes, "too long: \(name.utf8.count) bytes")
                check.require(DownloadNaming.sanitized(name) == name, "a second pass changes it")
                let taken: Set = [name, name + " 2", "\(name) 3"]
                let unique = DownloadNaming.unique(name) { taken.contains($0) }
                check.require(!taken.contains(unique) && !unique.contains("/"), "unique gave \(unique.debugDescription)")
            })
        }

        /// How often `tag` appears, byte by byte and ignoring ASCII case, the way an HTML parser reads it.
        static func occurrences(of tag: String, in page: String) -> Int {
            let bytes = page.utf8.map { $0 >= 0x41 && $0 <= 0x5A ? $0 + 0x20 : $0 }, needle = Array(tag.utf8)
            var count = 0
            var index = 0
            while index + needle.count <= bytes.count {
                if bytes[index..<index + needle.count].elementsEqual(needle) { count += 1 }
                index += 1
            }
            return count
        }

        @Test func errorPagesNeverRunWhatTheyShow() {
            let attacks = ["\u{0600}</title><script>alert(1)</script>", "\u{0600}<script>", "</script><script>", "<\u{0338}script>", "\u{2028}'\";alert(1)//"]
            Fuzz.run("ErrorPage", corpus: attacks, generate: { gen in gen.text(parts: 1...6) }, check: { text, check in
                let escaped = ErrorPage.escape(text)
                check.require(!escaped.unicodeScalars.contains { "<>\"'".unicodeScalars.contains($0) }, "markup left in \(escaped.debugDescription)")
                let entities: [Unicode.Scalar: String] = ["<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;", "&": "&amp;"]
                let expected = text.unicodeScalars.map { entities[$0] ?? String(Character($0)) }.joined()
                check.require(escaped.unicodeScalars.elementsEqual(expected.unicodeScalars), "escaping changed the text")
                let literal = ErrorPage.javaScriptString(text)
                check.require(!literal.unicodeScalars.contains { $0 == "<" || $0 == ">" || $0.value < 0x20 || $0 == "\u{2028}" || $0 == "\u{2029}" }, "unsafe script literal")
                let decoded = try? JSONDecoder().decode(String.self, from: Data(literal.utf8))
                check.require(decoded.map { $0.unicodeScalars.elementsEqual(text.unicodeScalars) } == true, "the literal reads back as \(String(describing: decoded))")

                let page = ErrorPage.html(ErrorPageText(title: text, message: text, retry: text), url: URL(string: text), symbol: ErrorPage.Symbol.allCases[text.utf8.count % ErrorPage.Symbol.allCases.count], retriesWhenOnline: true)
                    for tag in ["<script", "</script", "<title", "</title", "<h1", "<main", "<button"] {
                    let count = Self.occurrences(of: tag, in: page)
                    check.require(count == 1, "\(count) \(tag) in the page")
                }
            })
        }

        @Test func shortcutsReadBackAsWritten() {
            let pieces = ["cmd", "Command", "ctrl", "opt", "alt", "shift", "\u{2318}", "\u{21E7}", "\u{2325}", "\u{2303}", "", " ", "+", "++"]
            let keys = ["t", "T", "]", "}", "+", "=", "f5", "F20", "f21", "tab", "Space", "\u{21E5}", "pageUp", "\u{2318}", "\u{00DF}", "\u{0130}", "\n"]
            Fuzz.run("KeyChord", corpus: FuzzCorpus.strings, generate: { gen -> String in
                if gen.chance(20) { return gen.text(parts: 1...3) }
                var parts: [String] = []
                for _ in 0..<gen.int(0...4) { parts.append(gen.pick(pieces)) }
                let key = gen.chance(80) ? gen.pick(keys) : String(Character(gen.scalar()))
                return parts.joined(separator: gen.pick(["+", "", " + "])) + gen.pick(["+", ""]) + key
            }, check: { text, check in
                guard let chord = KeyChord(parsing: text) else { return }
                check.require(KeyChord.namedKeys[chord.key] != nil || chord.key.count == 1, "key \(chord.key.debugDescription)")
                check.require(KeyChord(parsing: chord.text) == chord, "\(chord.text.debugDescription) reads back as \(String(describing: KeyChord(parsing: chord.text)))")
                if KeyChord.namedKeys[chord.key] != nil || chord.key.unicodeScalars.allSatisfy({ $0.value > 0x20 && $0.value < 0x7F }) {
                    check.require(KeyChord(parsing: chord.symbols) == chord, "\(chord.symbols.debugDescription) reads back differently")
                }
                let stored = try? JSONDecoder().decode(KeyChord.self, from: JSONEncoder().encode(chord))
                check.require(stored == chord, "stored as \(String(describing: stored))")
                if let problem = Shortcuts().problem(adding: chord, to: CommandInvocation(.tabsNew)), case .needsModifier = problem {
                    check.require(!chord.hasEnoughModifiers, "refused a chord with modifiers")
                }
                _ = PageKey(parsing: text)
            })
        }

        @Test func pageWatchReadsAnyPage() {
            let page = ["$79.99", "79,99 \u{20AC}", "1.234,56 EUR", "US$ 1,000,000.00", "sold out", "in stock", "Add to cart", "price", "10:42", "5 minutes ago"]
            Fuzz.run("PageWatch", generate: { gen -> [String] in
                var texts: [String] = []
                for _ in 0..<3 {
                    var text = ""
                    for _ in 0..<gen.int(0...10) { text += (gen.chance(50) ? gen.pick(page) : gen.text(parts: 1...2)) + gen.pick([" ", "\n", "\n\n"]) }
                    texts.append(text)
                }
                let condition = gen.pick(["notify me when price below ", "watch for ", "tell me if \"", "price drops", "back in stock", "", "page"])
                return texts + [condition + gen.text(parts: 0...2)]
            }, check: { texts, check in
                let old = PageWatchText.normalized(texts[0], limit: 500), new = PageWatchText.normalized(texts[1])
                check.require(old.count <= 500 && !old.contains("\n\n"), "normalized text breaks its limit")
                let condition = WatchCondition(texts[3])
                switch condition {
                case .textAppears(let wanted), .custom(let wanted): check.require(!wanted.isEmpty, "an empty condition")
                case .priceBelow(let amount), .priceAbove(let amount): check.require(!amount.isNaN, "a NaN price")
                default: break
                }
                if case .priceReached(let price)? = condition.evaluate(old: old, new: new) { check.require(price.amount > 0, "price \(price.amount)") }
                check.require(WatchPriceScan.prices(in: texts[2], limit: 5).allSatisfy { $0.amount > 0 && !$0.text.isEmpty }, "a price that isn't one")
                check.require(PageWatchDiff(old: old, new: new).summary(limit: 300).count <= 300, "summary over its limit")
                if let wanted = PageWatchRequest.condition(fromTyped: texts[3]) { check.require(!wanted.isEmpty && wanted.lowercased() != "page", "condition \(wanted)") }
            })
        }

        /// A frame's answer as JSON: real keys with hostile values, numbers past what `Int` holds included.
        static func frameAnswer(_ gen: inout FuzzGen) -> JSONValue {
            let numbers: [Double] = [0, 1, -1, 2.5, 1e300, -1e300, 9.3e18, -9.3e18, .infinity, -.infinity, .nan, 4_294_967_296]
            var values: [JSONValue] = []
            for _ in 0..<4 { values.append(.number(gen.pick(numbers))) }
            let point: JSONValue = .object(["index": values[0], "x": values[1], "y": values[2]])
            let box: JSONValue = .object(["x": values[1], "y": values[3], "width": values[2], "height": values[0]])
            let element: JSONValue = .object(["ref": .string(gen.pick(["e1", "f2:e1", "", "f:e", gen.word()])), "score": values[3], "box": box, "onScreen": .bool(true)])
            return .object([
                "ok": .bool(gen.chance(90)), "count": values[gen.below(4)],
                "frame": .object(["token": .string(gen.pick(["a", "b", "c"])), "path": .array(Array(values.prefix(gen.below(4)))), "url": .string(gen.text(parts: 0...1))]),
                "viewport": .object(["width": values[1], "height": values[2]]), "children": .array([point, point]), "focused": values[gen.below(4)],
                "elements": .array([element, element]), "text": .string(gen.text(parts: 0...2)), "snapshot": .string("[ref=e1] " + gen.word()),
            ])
        }

        @Test func frameAnswersNeverCrashTheMerge() {
            Fuzz.run("PageFrames", generate: { gen -> [Int: JSONValue] in
                var answers: [Int: JSONValue] = [:]
                for frame in 0..<gen.int(1...5) { answers[frame] = Self.frameAnswer(&gen) }
                return answers
            }, check: { answers, check in
                let layouts = PageFrames.layouts(answers)
                let focused = PageFrames.focusedFrame(in: layouts)
                check.require(focused == 0 || layouts[focused] != nil, "focus in a frame that isn't there")
                for frame in answers.keys { _ = PageFrames.placement(of: frame, in: layouts) }
                if let merged = try? PageFrames.mergeFind(answers, limit: 3), case .array(let elements)? = merged["elements"] {
                    check.require(elements.count <= 3, "more elements than the limit")
                    if let ref = PageFrames.first(in: merged) { check.require(PageRef(ref.description) == ref, "ref \(ref) reads back differently") }
                }
                _ = PageFrames.adjust(["clicked": .object(["ref": .string("e1")]), "token": .string("t")], frame: 1, layouts: layouts)
                check.require(!PageFrames.content(.snapshot, answers: answers, marker: "m").contains("[ref=f0:"), "a ref into frame 0")
                if let point = PageFrames.viewPoint(PagePoint(x: 10, y: 10), zoom: answers.count == 1 ? 0 : 2, width: 100, height: 100) {
                    check.require(point.x >= 0 && point.y >= 0 && point.x < 100 && point.y < 100, "point outside the view")
                }
            })
        }

        @Test func pageRefsReadBackAsWritten() {
            Fuzz.run("PageRef", corpus: ["f2:e1", "f0:e1", "f-1:e1", "f+2:e1", "f99999999999999999999:e1", "f2:", "f:e1", "f2:e1:x"], generate: { gen in
                gen.pick(["f", "e", ""]) + gen.pick(["2", "-0", "9223372036854775808", ""]) + gen.pick([":", "::", ""]) + gen.text(parts: 0...2)
            }, check: { text, check in
                guard let ref = PageRef(text) else { return }
                check.require(PageRef(ref.description) == ref && ref.frame >= 0, "\(ref.description.debugDescription) reads back differently")
            })
        }

        @Test func releaseNotesAndCrashReportsKeepTheirShape() {
            let secrets = ["/Users/alice/plans.txt", "alice@example.com", "https://intranet.example/private", "3F2504E0-4F89-11D3-9A0C-0305E82C3301"]
            Fuzz.run("ReleaseNotes and CrashReports", generate: { gen -> String in
                var lines: [String] = []
                for _ in 0..<gen.int(0...12) {
                    let line = gen.pick(["## ", "- New: ", "- Fixed:", "  ", "_2026-12-16_", "- ", "", "#"]) + gen.text(parts: 0...2)
                    lines.append(line)
                }
                return lines.joined(separator: gen.pick(["\n", "\r\n", "\r"]))
            }, check: { text, check in
                let notes = ReleaseNotes(markdown: text)
                for section in notes.sections {
                    check.require(!section.title.contains(where: \.isNewline), "a title over two lines")
                    _ = notes.markdown(for: section.title)
                }
                _ = ReleaseNotes.whatsNew(current: notes.current(version: "1"), seen: [])

                let secret = secrets[text.utf8.count % secrets.count]
                // MetricKit's fields are short. The redactor's patterns take quadratic time on long runs
                // of letters or slashes, which only slows this test down.
                let short = String(text.prefix(200))
                let payload = """
                {"timeStampEnd":\(FuzzGen.quoted(short)),"crashDiagnostics":[{"diagnosticMetaData":{"exceptionType":1e300,"signal":\(FuzzGen.quoted(secret + " " + short)),
                "appVersion":\(FuzzGen.quoted(secret)),"osVersion":-9.3e18},"callStackTree":{"callStacks":[{"threadAttributed":true,"callStackRootFrames":[
                {"binaryName":\(FuzzGen.quoted(secret)),"offsetIntoBinaryTextSegment":1e300,"subFrames":[{"binaryName":"Koru","offsetIntoBinaryTextSegment":-0}]}]}]}}],
                "hangDiagnostics":[{"diagnosticMetaData":{"hangDuration":9.3e18}}]}
                """
                let reports = CrashReport.reports(fromMetricKit: Data(payload.utf8), now: Date(timeIntervalSince1970: 0))
                check.require(reports.count == 2, "\(reports.count) reports")
                for report in reports {
                    let leaked = ["alice", "intranet", "3F2504E0"].filter { report.text.contains($0) }
                    check.require(leaked.isEmpty && report.issueURL()?.host == "github.com", "\(leaked) leaked into \(report.text.debugDescription)")
                }
            })
        }
    }
}
