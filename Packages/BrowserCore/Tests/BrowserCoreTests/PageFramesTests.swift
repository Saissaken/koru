import Foundation
import Testing
@testable import BrowserCore

@Suite struct PageFramesTests {
    func json(_ text: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    /// The page with a visible iframe at (100, 50) holding another at (10, 20), and a hidden one.
    func page() throws -> [Int: JSONValue] {
        [
            0: try json(#"""
            {"ok":true,"frame":{"token":"top","path":[],"url":"https://example.com/"},"viewport":{"width":800,"height":600},
             "children":[{"index":0,"x":100,"y":50}],"count":1,
             "elements":[{"ref":"e1","tag":"button","text":"Accept all cookies","score":3,"box":{"x":5,"y":5,"width":10,"height":10},"onScreen":true}]}
            """#),
            1: try json(#"""
            {"ok":true,"frame":{"token":"consent","path":[0],"url":"https://consent.example/"},"viewport":{"width":400,"height":300},
             "children":[{"index":0,"x":10,"y":20}],"count":2,
             "elements":[{"ref":"e1","tag":"button","text":"Accept","score":7,"box":{"x":20,"y":30,"width":40,"height":10},"onScreen":true},
                         {"ref":"e2","tag":"a","text":"Accept terms","score":3,"box":{"x":20,"y":900,"width":40,"height":10},"onScreen":true}]}
            """#),
            2: try json(#"""
            {"ok":true,"frame":{"token":"inner","path":[0,0]},"children":[],"count":1,
             "elements":[{"ref":"e7","tag":"input","box":{"x":1,"y":2,"width":3,"height":4},"onScreen":true}]}
            """#),
            3: try json(#"""
            {"ok":true,"frame":{"token":"tracker","path":[1]},"children":[],"count":1,"elements":[{"ref":"e1","tag":"a"}]}
            """#),
            // Frame 1 again, under the number of a later hello.
            4: try json(#"{"ok":true,"frame":{"token":"consent","path":[0]},"children":[],"count":0,"elements":[]}"#),
        ]
    }

    @Test func refsNameTheirFrame() {
        #expect(PageRef("e12") == PageRef(frame: 0, element: "e12"))
        #expect(PageRef(" f2:e15 ") == PageRef(frame: 2, element: "e15"))
        #expect(PageRef("f2:e15")?.description == "f2:e15")
        #expect(PageRef(frame: 0, element: "e3").description == "e3")
        for bad in ["", "f:e1", "fx:e1", "f2:", "f0:e1", "f2:e1:e2"] { #expect(PageRef(bad) == nil, "\(bad)") }
    }

    @Test func framesAddUpTheirIframesOffsets() throws {
        let layouts = PageFrames.layouts(try page())
        #expect(PageFrames.placement(of: 0, in: layouts) == .placed(PagePoint(x: 0, y: 0)))
        #expect(PageFrames.placement(of: 1, in: layouts) == .placed(PagePoint(x: 100, y: 50)))
        #expect(PageFrames.placement(of: 2, in: layouts) == .placed(PagePoint(x: 110, y: 70)))
        #expect(PageFrames.placement(of: 3, in: layouts) == .hidden)
        #expect(PageFrames.placement(of: 9, in: layouts) == .unknown)
        #expect(PageFrames.frame(at: [0, 0], in: layouts) == 2)
        #expect(PageFrames.duplicates(in: try page()) == [4])
    }

    @Test func findMergesFramesBestFirst() throws {
        var answers = try page()
        answers[4] = nil
        let merged = try PageFrames.mergeFind(answers, limit: 3)
        #expect(merged["count"] == .number(4))
        guard case .array(let elements)? = merged["elements"] else { Issue.record("no elements"); return }
        #expect(elements.map { $0["ref"]?.stringValue } == ["f1:e1", "e1", "f1:e2"])
        #expect(elements[0]["box"] == .object(["x": .number(120), "y": .number(80), "width": .number(40), "height": .number(10)]))
        #expect(elements[0]["frame"] == .string("https://consent.example/"))
        #expect(elements[0]["score"] == nil && elements[1]["score"] == nil)
        // Below the main viewport once placed in it.
        #expect(elements[2]["onScreen"] == .bool(false))
        #expect(PageFrames.first(in: merged) == PageRef(frame: 1, element: "e1"))
    }

    @Test func thePagesOwnErrorIsTheAgents() throws {
        let answers = [0: try json(#"{"ok":false,"error":"Not a valid CSS selector: [["}"#)]
        #expect(throws: CommandError.unavailable("Not a valid CSS selector: [[")) { try PageFrames.mergeFind(answers, limit: 5) }
        #expect(throws: CommandError.self) { try PageFrames.mergeFind([:], limit: 5) }
    }

    @Test func answersLeaveBookkeepingOut() throws {
        let layouts = PageFrames.layouts(try page())
        let details: [String: JSONValue] = [
            "clicked": .object(["ref": .string("e1"), "tag": .string("button"), "box": .object(["x": .number(1), "y": .number(2), "width": .number(3), "height": .number(4)]), "onScreen": .bool(true)]),
            "point": .object(["x": .number(1), "y": .number(1)]), "hit": .bool(true), "token": .string("consent"), "trusted": .bool(true),
        ]
        let adjusted = PageFrames.adjust(details, frame: 1, layouts: layouts)
        #expect(adjusted["point"] == nil && adjusted["hit"] == nil && adjusted["token"] == nil)
        #expect(adjusted["trusted"] == .bool(true))
        #expect(adjusted["clicked"]?["ref"] == .string("f1:e1"))
        #expect(adjusted["clicked"]?["box"]?["x"] == .number(101))
        // A frame Koru can't place keeps no box.
        let unplaced = PageFrames.adjust(details, frame: 7, layouts: layouts)
        #expect(unplaced["clicked"]?["box"] == nil && unplaced["clicked"]?["ref"] == .string("f7:e1"))
        #expect(PageFrames.adjust(details, frame: 0, layouts: [:])["clicked"]?["ref"] == .string("e1"))
    }

    @Test func focusFollowsFocusedIframes() {
        let layouts: [Int: PageFrameLayout] = [
            0: PageFrameLayout(token: "a", path: [], focused: 1),
            3: PageFrameLayout(token: "b", path: [1], focused: 0),
            5: PageFrameLayout(token: "c", path: [1, 0]),
        ]
        #expect(PageFrames.focusedFrame(in: layouts) == 5)
        #expect(PageFrames.focusedFrame(in: [0: PageFrameLayout(token: "a", path: [], focused: 4)]) == 0)
    }

    @Test func readAddsVisibleFramesText() throws {
        var answers = try page()
        answers[1] = try json(#"{"ok":true,"frame":{"token":"consent","path":[0],"url":"https://consent.example/"},"children":[],"text":" We use cookies. "}"#)
        answers[3] = try json(#"{"ok":true,"frame":{"token":"tracker","path":[1]},"children":[],"text":"hidden"}"#)
        let text = PageFrames.text(main: "Hello", answers: answers, marker: "abc123")
        #expect(text == "Hello\n\n<<frame abc123 https://consent.example/>>\nWe use cookies.")
    }

    @Test func viewPointsFollowZoom() {
        #expect(PageFrames.viewPoint(PagePoint(x: 100, y: 50), zoom: 1.5, width: 1000, height: 800) == PagePoint(x: 150, y: 75))
        #expect(PageFrames.viewPoint(PagePoint(x: 700, y: 50), zoom: 1.5, width: 1000, height: 800) == nil)
        #expect(PageFrames.viewPoint(PagePoint(x: -1, y: 50), zoom: 1, width: 1000, height: 800) == nil)
        #expect(PagePoint(centerOf: .object(["x": .number(10), "y": .number(20), "width": .number(4), "height": .number(6)])) == PagePoint(x: 12, y: 23))
    }
}
