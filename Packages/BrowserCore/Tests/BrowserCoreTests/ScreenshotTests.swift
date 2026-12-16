import Foundation
import Testing
@testable import BrowserCore

@Suite struct ScreenshotTests {
    func request(_ arguments: [String: CommandValue] = [:], id: CommandID = .screenshotCapture, canPick: Bool = false) throws -> ScreenshotRequest {
        let invocation = CommandInvocation(id, arguments)
        _ = try CommandCatalog().validate(invocation)
        return try ScreenshotRequest(invocation, canPick: canPick)
    }

    @Test func commandsAreInTheCatalog() throws {
        for id in [CommandID.screenshotCapture, .screenshotCopyPage] {
            let descriptor = try #require(CommandCatalog().descriptor(id))
            #expect(descriptor.showsInCommandBar)
            #expect(descriptor.availableToAgents)
            #expect(descriptor.choiceArgument == nil)
            #expect(descriptor.arguments.contains { $0.name == "id" && !$0.isRequired })
        }
    }

    @Test func withoutModeThePersonPicks() throws {
        #expect(try request(canPick: true) == .pick(.area))
        #expect(try request(["mode": .string("element")], canPick: true) == .pick(.element))
        #expect(throws: CommandError.missingArgument("mode")) { try request() }
        #expect(throws: CommandError.missingArgument("selector")) { try request(["mode": .string("element")]) }
    }

    @Test func readsModes() throws {
        #expect(try request(["mode": .string("page")]) == .page)
        #expect(try request(["mode": .string("PAGE")]) == .page)
        #expect(try request(id: .screenshotCopyPage) == .page)
        #expect(try request(["mode": .string("area")]) == .visible)
        #expect(try request(["mode": .string("element"), "selector": .string(" h1 ")]) == .element(selector: "h1"))
        #expect(try request(["selector": .string("main")]) == .element(selector: "main"))
        #expect(throws: CommandError.invalidValue("mode (area, element, page)", "window")) { try request(["mode": .string("window")]) }
    }

    @Test func areaNeedsAFullRectangle() throws {
        let full: [String: CommandValue] = ["x": .integer(10), "y": .integer(20), "width": .integer(300), "height": .integer(200)]
        #expect(try request(full) == .area(ScreenshotRect(x: 10, y: 20, width: 300, height: 200)))
        var withMode = full
        withMode["mode"] = .string("area")
        #expect(try request(withMode) == .area(ScreenshotRect(x: 10, y: 20, width: 300, height: 200)))
        #expect(throws: CommandError.missingArgument("height")) {
            try request(["x": .integer(0), "y": .integer(0), "width": .integer(10)])
        }
        #expect(throws: CommandError.invalidValue("width", "0")) {
            try request(["x": .integer(0), "y": .integer(0), "width": .integer(0), "height": .integer(10)])
        }
    }

    @Test func argumentsMustMatchTheMode() {
        #expect(throws: CommandError.self) { try request(["mode": .string("page"), "selector": .string("h1")]) }
        #expect(throws: CommandError.self) { try request(["mode": .string("element"), "selector": .string("h1"), "x": .integer(1)]) }
    }

    @Test func dragGoesAnyWayAndStaysInTheView() throws {
        let rect = try #require(ScreenshotGeometry.dragRect(from: (x: 300, y: 200), to: (x: 100, y: 50), viewWidth: 1000, viewHeight: 800))
        #expect(rect == ScreenshotRect(x: 100, y: 50, width: 200, height: 150))
        let clamped = try #require(ScreenshotGeometry.dragRect(from: (x: 900, y: 700), to: (x: 1200, y: 900), viewWidth: 1000, viewHeight: 800))
        #expect(clamped == ScreenshotRect(x: 900, y: 700, width: 100, height: 100))
        #expect(ScreenshotGeometry.dragRect(from: (x: 10, y: 10), to: (x: 12, y: 40), viewWidth: 1000, viewHeight: 800) == nil)
    }

    @Test func cssPixelsBecomeViewPoints() throws {
        // Page zoom 125%: a 1000 pt wide view shows 800 CSS pixels.
        let zoomed = try #require(ScreenshotGeometry.viewRect(ScreenshotRect(x: 80, y: 40, width: 160, height: 80),
                                                              cssViewportWidth: 800, viewWidth: 1000, viewHeight: 700))
        #expect(zoomed == ScreenshotRect(x: 100, y: 50, width: 200, height: 100))
        // Cut to what's on screen.
        let cut = try #require(ScreenshotGeometry.viewRect(ScreenshotRect(x: -50, y: 600, width: 200, height: 400),
                                                           cssViewportWidth: 1000, viewWidth: 1000, viewHeight: 700))
        #expect(cut == ScreenshotRect(x: 0, y: 600, width: 150, height: 100))
        #expect(ScreenshotGeometry.viewRect(ScreenshotRect(x: 0, y: 900, width: 100, height: 100),
                                            cssViewportWidth: 1000, viewWidth: 1000, viewHeight: 700) == nil)
    }

    @Test func longPagesAreScaledDown() {
        #expect(ScreenshotGeometry.renderScale(width: 1280, height: 4000, preferred: 2) == 2)
        let long = ScreenshotGeometry.renderScale(width: 1280, height: 40_000, preferred: 2)
        #expect(long < 1)
        #expect(1280 * long * 40_000 * long <= ScreenshotGeometry.maxPixels + 1)
        #expect(40_000 * long <= ScreenshotGeometry.maxPixelSide + 1)
    }

    @Test func elementScriptInputAndAnswer() throws {
        func decoded(_ json: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)) }
        #expect(try decoded(ScreenshotElement.input(selector: "#main")) == .object(["selector": .string("#main")]))
        #expect(try decoded(ScreenshotElement.input(x: 10, y: 20, viewWidth: 1000))
            == .object(["x": .number(10), "y": .number(20), "viewWidth": .number(1000)]))
        let box = try ScreenshotElement.box(from: #"{"ok":true,"x":1,"y":2,"width":30,"height":40,"viewportWidth":800}"#)
        #expect(box == ScreenshotElement.Box(rect: ScreenshotRect(x: 1, y: 2, width: 30, height: 40), viewportWidth: 800))
        #expect(throws: CommandError.unavailable("Nothing is there.")) { try ScreenshotElement.box(from: #"{"ok":false,"error":"Nothing is there."}"#) }
        #expect(throws: CommandError.self) { try ScreenshotElement.box(from: "nope") }
        #expect(throws: CommandError.self) { try ScreenshotElement.box(from: #"{"ok":true,"x":0,"y":0,"width":0,"height":5}"#) }
        #expect(ScreenshotElement.script.contains("getBoundingClientRect"))
    }
}
