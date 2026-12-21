#if DEBUG
import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteSweepTests {
    private let wiki = SiteSweep.Site("Wiki", "https://wiki.example/")

    @Test func listIsAboutThirtyDistinctHTTPSSites() {
        let sites = SiteSweep.sites
        #expect((25...40).contains(sites.count))
        #expect(Set(sites.map(\.name)).count == sites.count)
        #expect(Set(sites.compactMap(\.url.host)).count == sites.count)
        #expect(sites.allSatisfy { $0.url.scheme == "https" })
    }

    @Test func classifiesWorstFirst() {
        func outcome(status: Int? = 200, seconds: Double = 1, timedOut: Bool = false, crashes: Int = 0, errors: [String] = []) -> SiteSweep.Outcome {
            SiteSweep.classify(status: status, seconds: seconds, timedOut: timedOut, crashes: crashes, errors: errors)
        }
        #expect(outcome() == .ok)
        #expect(outcome(status: nil) == .ok)
        #expect(outcome(status: 302) == .ok)
        #expect(outcome(seconds: SiteSweep.slowAfter + 0.1) == .slow)
        #expect(outcome(timedOut: true) == .slow)
        #expect(outcome(status: 403) == .error)
        #expect(outcome(errors: ["hostNotFound"]) == .error)
        #expect(outcome(status: 500, timedOut: true) == .error)
        #expect(outcome(status: 500, crashes: 1, errors: ["crashed"]) == .crash)
    }

    @Test func resultClassifiesItself() {
        let result = SiteSweep.Result(site: wiki, finalURL: nil, status: nil, seconds: 20, timedOut: true, crashes: 0, errors: [])
        #expect(result.outcome == .slow)
        #expect(result.name == "Wiki" && result.url == wiki.url)
    }

    @Test func jsonRoundTrips() throws {
        let report = SiteSweep.Report(date: Date(timeIntervalSince1970: 1_800_000_000), environment: "Koru 1, macOS 26", results: [
            SiteSweep.Result(site: wiki, finalURL: URL(string: "https://www.wiki.example/home"), status: 200, seconds: 1.25, timedOut: false, crashes: 0, errors: []),
        ])
        let data = try SiteSweep.json(report)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"outcome\" : \"ok\""))
        #expect(text.contains("\"date\" : \"2027-01-15T08:00:00Z\""))
        #expect(try SiteSweep.decode(data) == report)
    }

    @Test func markdownHasASummaryAndOneRowPerSite() {
        let report = SiteSweep.Report(date: Date(timeIntervalSince1970: 1_800_000_000), environment: "Koru 1", results: [
            SiteSweep.Result(site: wiki, finalURL: wiki.url, status: 200, seconds: 1.25, timedOut: false, crashes: 0, errors: []),
            SiteSweep.Result(site: SiteSweep.Site("Shop", "https://shop.example/"), finalURL: URL(string: "https://shop.example/login"),
                             status: 403, seconds: 3, timedOut: false, crashes: 0, errors: ["blocked | denied"]),
            SiteSweep.Result(site: SiteSweep.Site("Video", "https://video.example/"), finalURL: nil,
                             status: nil, seconds: 20, timedOut: true, crashes: 2, errors: []),
        ])
        let markdown = SiteSweep.markdown(report)
        #expect(markdown.contains("### Top-site sweep, 2027-01-15"))
        #expect(markdown.contains("3 sites: 1 crash, 1 error, 0 slow, 1 ok."))
        #expect(markdown.contains("| Wiki | ✓ ok | 200 | 1.2 s | same | – |") || markdown.contains("| Wiki | ✓ ok | 200 | 1.3 s | same | – |"))
        #expect(markdown.contains("| Shop | ✗ error | 403 | 3.0 s | https://shop.example/login | blocked \\| denied |"))
        #expect(markdown.contains("| Video | ‼ crash | – | 20.0 s (timed out) | – | web process ended 2× |"))
        let rows = markdown.split(separator: "\n").filter { $0.hasPrefix("| ") && !$0.hasPrefix("| Site") }
        #expect(rows.count == 3)
    }

    @Test func cellsCannotBreakTheTable() {
        #expect(SiteSweep.cell("a|b\nc") == "a\\|b c")
        let long = SiteSweep.cell(String(repeating: "x", count: 500))
        #expect(long.count == 160 && long.hasSuffix("…"))
    }

    @Test func callSitesGetTheirOwnSection() {
        #expect(SiteSweep.sites.contains { $0.isCall && $0.url.host == "meet.google.com" })
        var call = SiteSweep.Result(site: SiteSweep.Site("Call", "https://call.example/", isCall: true), finalURL: nil,
                                    status: 200, seconds: 1, timedOut: false, crashes: 0, errors: [])
        call.camera = "playing 640x360 stopped 0x0"
        call.pageText = "Join | now"
        let markdown = SiteSweep.markdown(SiteSweep.Report(date: Date(timeIntervalSince1970: 0), environment: "Koru 1", results: [call]))
        #expect(markdown.contains("#### Video calls"))
        #expect(markdown.contains("- **Call**: camera playing 640x360 stopped 0x0. Page: Join \\| now"))
        #expect(!SiteSweep.markdown(SiteSweep.Report(date: Date(), environment: "", results: [])).contains("Video calls"))
    }
}
#endif
