import Foundation
import Testing
@testable import BrowserCore

@Suite struct ResponsiveViewportTests {
    @Test func noArgumentsToggles() throws {
        #expect(try ResponsiveViewport.choice(device: nil, width: nil, height: nil, current: nil) == .set(ResponsiveViewport(.iPhone)))
        let current = ResponsiveViewport(.iPad)
        #expect(try ResponsiveViewport.choice(device: nil, width: nil, height: nil, current: current) == .off)
    }

    @Test func devicesByName() throws {
        #expect(try ResponsiveViewport.choice(device: "iPad landscape", width: nil, height: nil, current: nil)
            == .set(ResponsiveViewport(width: 1180, height: 820, device: .iPadLandscape)))
        #expect(try ResponsiveViewport.choice(device: "OFF", width: nil, height: nil, current: nil) == .off)
        #expect(throws: ResponsiveViewport.ParseError.unknownDevice("pixel")) {
            try ResponsiveViewport.choice(device: "pixel", width: nil, height: nil, current: nil)
        }
    }

    @Test func customSizesNeedBothSidesInRange() throws {
        #expect(try ResponsiveViewport.choice(device: "iphone", width: 500, height: 900, current: nil)
            == .set(ResponsiveViewport(width: 500, height: 900)))
        #expect(throws: ResponsiveViewport.ParseError.badSize) {
            try ResponsiveViewport.choice(device: nil, width: 500, height: nil, current: nil)
        }
        #expect(throws: ResponsiveViewport.ParseError.badSize) {
            try ResponsiveViewport.choice(device: nil, width: 50, height: 900, current: nil)
        }
    }

    @Test func onlyPhonesAskForMobilePages() {
        #expect(ResponsiveViewport(.iPhoneSE).asksForMobilePages)
        #expect(!ResponsiveViewport(.iPad).asksForMobilePages)
        #expect(!ResponsiveViewport(width: 400, height: 800).asksForMobilePages)
        let agent = ResponsiveViewport.iPhoneUserAgent(safariVersion: "26.1")
        #expect(agent.contains("iPhone") && agent.contains("Version/26.1 Mobile/15E148"))
    }

    @Test func frameIsCenteredAndFitsTheCard() {
        let frame = ResponsiveViewport(.iPhone).frame(in: (width: 1_000, height: 700))
        #expect(frame.x == 304 && frame.y == 0 && frame.width == 393 && frame.height == 700)
        let wide = ResponsiveViewport(.iPadLandscape).frame(in: (width: 900, height: 1_000))
        #expect(wide.x == 0 && wide.width == 900 && wide.height == 820)
        #expect(ResponsiveViewport(.iPhone).label == "iPhone, 393 × 852")
    }
}

@Suite struct NetworkReportTests {
    static let entries = [
        NetworkEntry(url: "https://example.com/", type: "navigation", start: 0, duration: 120, transferSize: 5_000, decodedSize: 12_000, status: 200),
        NetworkEntry(url: "https://example.com/app.js", type: "script", start: 30, duration: 40, transferSize: 0, decodedSize: 80_000, status: 200),
        NetworkEntry(url: "https://api.example.com/items?page=2", type: "fetch", start: 300, duration: 15, transferSize: 900, decodedSize: 700, status: 404),
        NetworkEntry(url: "https://cdn.other.net/logo.png", type: "img", start: 50, duration: 10),
    ]

    @Test func sortsAndSums() {
        let report = NetworkReport.make(from: Self.entries)
        #expect(report.matched == 4)
        #expect(report.entries.map(\.start) == [0, 30, 50, 300])
        #expect(report.transferBytes == 5_900)
        #expect(report.fromCache == 1)
        #expect(report.failed == 1)
    }

    @Test func filters() {
        #expect(NetworkReport.make(from: Self.entries, type: "FETCH").entries.map(\.status) == [404])
        #expect(NetworkReport.make(from: Self.entries, contains: "EXAMPLE.com/app").matched == 1)
        #expect(NetworkReport.make(from: Self.entries, since: 30).entries.map(\.start) == [50, 300])
        #expect(NetworkReport.make(from: Self.entries, failedOnly: true).matched == 1)
        let limited = NetworkReport.make(from: Self.entries, limit: 2)
        #expect(limited.matched == 4 && limited.entries.map(\.start) == [50, 300])
    }

    @Test func thePageGetsItsOwnStatus() {
        let page = NetworkEntry(url: "https://a.test/", type: "navigation", start: 0, duration: 1)
        let report = NetworkReport.make(from: [page], failedOnly: true, documentStatus: 500)
        #expect(report.matched == 1 && report.entries.first?.status == 500)
        let known = NetworkEntry(url: "https://a.test/", type: "navigation", start: 0, duration: 1, status: 200)
        #expect(NetworkReport.make(from: [known], documentStatus: 500).entries.first?.status == 200)
    }

    @Test func readsThePageScriptOutput() {
        let json = """
        [{"url":"https://a.test/","type":"navigation","start":0,"duration":10.5,"transferSize":10,"encodedSize":5,"decodedSize":9,"status":null,"protocol":"h2"}]
        """
        let entries = NetworkReport.entries(fromJSON: json)
        #expect(entries.count == 1)
        #expect(entries.first?.networkProtocol == "h2" && entries.first?.status == nil)
        #expect(NetworkReport.entries(fromJSON: "not json").isEmpty)
        #expect(NetworkReport.entries(fromJSON: nil).isEmpty)
    }

    @Test func longAddressesAreCut() {
        let entry = NetworkEntry(url: String(repeating: "a", count: 5_000), type: "img", start: 0, duration: 0)
        #expect(entry.url.count == NetworkEntry.maxURLLength)
    }
}

@Suite struct DeveloperMenuTests {
    @Test func checkmarksFollowTheModes() {
        let on = MenuContext(areCachesDisabled: true, isResponsive: true)
        #expect(MenuItemState.state(for: CommandInvocation(.devDisableCaches), in: on).isChecked)
        #expect(MenuItemState.state(for: CommandInvocation(.devResponsive), in: on).isChecked)
        #expect(!MenuItemState.state(for: CommandInvocation(.devResponsive), in: MenuContext()).isChecked)
    }
}

@Suite struct DeveloperCommandTests {
    @Test func networkLogIsAReadOnlyToolAndTheModesAreYoursOnly() {
        #expect(MCPServer.isReadOnly(.pageNetwork))
        let catalog = CommandCatalog.builtIn
        #expect(catalog.first { $0.id == .pageNetwork }?.availableToAgents == true)
        #expect(catalog.first { $0.id == .devResponsive }?.availableToAgents == false)
        #expect(catalog.first { $0.id == .devDisableCaches }?.availableToAgents == false)
    }
}
