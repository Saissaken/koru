@testable import AdBlockRules
@testable import BrowserCore
import Foundation
import Testing

extension FuzzTests {
    /// Inputs the fuzz tests found, kept as fixed tests. FUZZ-n are the findings' ids.
    @Suite struct FuzzRegressionTests {
        /// FUZZ-1: a server's long "extension" crashed Koru; ". .name" and long names became hidden files.
        @Test func longOrDottedDownloadNamesStaySafe() {
            let crash = DownloadNaming.sanitized("a." + String(repeating: "b", count: 300))
            #expect(crash.count == 200 && crash.hasPrefix("a."))
            let cut = DownloadNaming.sanitized("x." + String(repeating: "y", count: 199))
            #expect(!cut.hasPrefix("."))
            #expect(DownloadNaming.sanitized(". .profile") == "profile")
            let emoji = DownloadNaming.sanitized(String(repeating: "\u{1F600}", count: 150) + ".pdf")
            #expect(emoji.utf8.count <= 255 && emoji.hasSuffix(".pdf"))
        }

        /// FUZZ-2: any host starting with "127." passed as this Mac, so plain HTTP showed no warning.
        @Test func onlyLoopbackAddressesAreLocal() {
            #expect(!SiteAddress.isLocalHost("127.0.0.1.attacker.example"))
            #expect(!SiteAddress.isLocalHost("127.evil.com"))
            #expect(SiteAddress.isLocalHost("127.1.2.3"))
            let url = URL(string: "http://127.0.0.1.attacker.example/login")
            #expect(ConnectionSecurity.evaluate(url: url, hasOnlySecureContent: true, certificateProblem: nil) == .notSecure)
        }

        /// FUZZ-3: "<" inside a larger Character (after U+0600) wasn't escaped, so error page text could add a script.
        @Test func errorPageEscapesEveryAngleBracket() {
            #expect(ErrorPage.escape("\u{0600}<script>") == "\u{0600}&lt;script&gt;")
            let text = ErrorPageText(title: "\u{0600}</title><script>alert(1)</script>", message: "m", retry: "r")
            let page = ErrorPage.html(text, url: nil, symbol: ErrorPage.Symbol.allCases[0], retriesWhenOnline: false)
            #expect(page.components(separatedBy: "<script>").count == 2)
        }

        /// FUZZ-4: numbers too big for Int in a frame's answer or a MetricKit payload crashed Koru.
        @Test func hugeNumbersInAnswersDontCrash() throws {
            let answer = try JSONDecoder().decode(JSONValue.self, from: Data(#"""
            {"ok":true,"frame":{"token":"t","path":[1e300]},"children":[{"index":1e300,"x":0,"y":0}],"focused":-1e300,"count":1e300,"elements":[]}
            """#.utf8))
            #expect(PageFrameLayout(answer)?.path == nil)
            #expect(try PageFrames.mergeFind([0: answer], limit: 1)["count"] == .number(0))
            let payload = #"{"crashDiagnostics":[{"diagnosticMetaData":{"exceptionType":1e300},"callStackTree":{"callStacks":[{"callStackRootFrames":[{"binaryName":"Koru","offsetIntoBinaryTextSegment":9.3e18}]}]}}]}"#
            let report = try #require(CrashReport.reports(fromMetricKit: Data(payload.utf8)).first)
            #expect(report.frames == ["Koru"])
        }

        /// FUZZ-9: a MetricKit date with tag characters crashed DateFormatter (Foundation on Linux).
        @Test func oddCrashDatesAreIgnored() {
            let payload = #"{"timeStampEnd":" 󠁧","crashDiagnostics":[{}]}"#
            let now = Date(timeIntervalSince1970: 7)
            #expect(CrashReport.reports(fromMetricKit: Data(payload.utf8), now: now).first?.date == now)
        }

        /// FUZZ-5: negative or huge indexes in the cookie banner rules crashed loading them.
        @Test func cookieBannerRulesRefuseBadIndexes() {
            let negative = #"{"v":1,"s":["a"],"r":[],"index":{"genericRuleRange":[-1,0],"frameRuleRange":[0,0],"specificRuleRange":[0,0],"genericStringEnd":0,"frameStringEnd":0}}"#
            #expect(throws: (any Error).self) { _ = try CookieBannerRules(data: Data(negative.utf8)) }
            #expect(throws: (any Error).self) { _ = try CookieBannerRules(data: Data(#"{"v":1,"s":[],"r":[],"index":7}"#.utf8)) }
            let huge = #"{"v":1,"s":["a"],"r":[["n",0,0,"",0,[9223372036854775807],[],[],[],[]]],"index":{"genericRuleRange":[0,1],"frameRuleRange":[0,1],"specificRuleRange":[0,1],"genericStringEnd":1,"frameStringEnd":1}}"#
            let rules = try? CookieBannerRules(data: Data(huge.utf8))
            #expect(rules?.json(url: "https://example.com/", mainFrame: false).hasPrefix(#"{"v":1,"s":[""]"#) == true)
        }

        /// FUZZ-6: "@@^" in a filter list turned blocking off everywhere; "^" blocked every request.
        @Test func patternsForEveryAddressAreSkipped() {
            for line in ["@@^", "^", "@@*^|", "||^", "*^*$important"] {
                let output = FilterListConverter.convert(line)
                #expect(output.blocking.isEmpty && output.exceptions.isEmpty, "\(line)")
            }
            #expect(!FilterListConverter.convert("||ads.example^").blocking.isEmpty)
        }

        /// FUZZ-7: a bare CR, LF or NUL in a header was kept, which other HTTP parsers read differently.
        @Test func headersWithBareLineBreaksAreRefused() {
            for raw in ["X: a\nContent-Length: 5", "X: a\rContent-Length: 5", "Content-Length: 5\0"] {
                let data = Data("POST /s/mcp HTTP/1.1\r\n\(raw)\r\n\r\nhello".utf8)
                #expect(HTTPParser.parse(data, maxBodySize: 64) == .invalid(HTTPResponse(status: 400)), "\(raw.debugDescription)")
            }
        }

        /// FUZZ-8: "localhost:@attacker.example" typed in the address bar opened attacker.example over plain HTTP.
        @Test func userInfoIsntReadAsTheHost() {
            #expect(AddressInput.resolve("localhost:@attacker.example") == .search("localhost:@attacker.example"))
            #expect(AddressInput.resolve("example.com:80@attacker.example/") == .search("example.com:80@attacker.example/"))
            #expect(AddressInput.resolve("example.com/@user") == .url(URL(string: "https://example.com/@user")!))
        }
    }
}
