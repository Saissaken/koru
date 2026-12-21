import Foundation
import Testing
@testable import BrowserCore

@Suite struct PageActionTests {
    func action(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) throws -> PageAction? {
        let invocation = CommandInvocation(id, arguments)
        _ = try CommandCatalog().validate(invocation)
        return try PageAction(invocation)
    }

    func input(_ action: PageAction?) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(try #require(action).input.utf8))
    }

    @Test func pageToolsAreAgentTools() throws {
        for id in [CommandID.pageRead, .pageSnapshot, .pageFind, .pageClick, .pageType, .pageScroll, .pageScreenshot] {
            let descriptor = try #require(CommandCatalog().descriptor(id))
            #expect(descriptor.availableToAgents)
            #expect(!descriptor.showsInCommandBar)
            #expect(descriptor.arguments.contains { $0.name == "id" && !$0.isRequired })
        }
    }

    @Test func findDefaultsAndLimits() throws {
        let find = try input(action(.pageFind))
        #expect(find["action"] == .string("find"))
        #expect(find["limit"] == .number(Double(PageAction.defaultFindLimit)))
        #expect(find["match"] == nil && find["selector"] == nil)

        let byText = try input(action(.pageFind, ["text": .string("  Sign in "), "limit": .integer(5)]))
        #expect(byText["match"] == .string("Sign in"))
        #expect(byText["limit"] == .number(5))

        #expect(throws: CommandError.self) { try action(.pageFind, ["limit": .integer(0)]) }
        #expect(throws: CommandError.self) { try action(.pageFind, ["limit": .integer(1000)]) }
    }

    @Test func clickNeedsATarget() throws {
        #expect(throws: CommandError.missingArgument("ref, selector or text")) { try action(.pageClick) }
        #expect(throws: CommandError.missingArgument("ref, selector or text")) { try action(.pageClick, ["text": .string("  ")]) }
        let click = try input(action(.pageClick, ["ref": .string("e3")]))
        #expect(click["action"] == .string("click"))
        #expect(click["target"]?["ref"] == .string("e3"))
        let next = try #require(try action(.pageClick, ["text": .string("Next")]))
        #expect(next.mayNavigate)
        #expect(next == .click(PageTarget(match: "Next"), trusted: true))
        #expect(try action(.pageClick, ["ref": .string("f2:e3"), "trusted": .boolean(false)]) == .click(PageTarget(ref: "f2:e3"), trusted: false))
        #expect(throws: CommandError.self) { try action(.pageClick, ["ref": .string("f:e3")]) }
    }

    @Test func typeDefaults() throws {
        let typed = try input(action(.pageType, ["text": .string("hello \"world\"\n</script>"), "field": .string("Email")]))
        #expect(typed["text"] == .string("hello \"world\"\n</script>"))
        #expect(typed["clear"] == .bool(true))
        #expect(typed["submit"] == .bool(false))
        #expect(typed["target"]?["match"] == .string("Email"))
        #expect(typed["target"]?["editable"] == .bool(true))

        let focused = try input(action(.pageType, ["text": .string("x"), "clear": .boolean(false), "submit": .boolean(true)]))
        #expect(focused["target"] == nil)
        #expect(focused["clear"] == .bool(false))
        let submitting = try #require(try action(.pageType, ["text": .string("x"), "submit": .boolean(true)]))
        #expect(submitting.mayNavigate)
        let plain = try #require(try action(.pageType, ["text": .string("x")]))
        #expect(!plain.mayNavigate)
        #expect(throws: CommandError.missingArgument("text")) { try action(.pageType) }
        #expect(try action(.pageType, ["text": .string("x"), "trusted": .boolean(false)])
            == .type(text: "x", target: nil, clear: true, submit: false, trusted: false))
    }

    @Test func stepsAimAtOneElement() throws {
        let click = try #require(try action(.pageClick, ["text": .string("Accept")]))
        let prepare = try #require(PageAction.answer(click.input(element: "e4", step: .prepare)))
        #expect(prepare["action"] == .string("click"))
        #expect(prepare["phase"] == .string("prepare"))
        #expect(prepare["target"] == .object(["ref": .string("e4")]))
        // Without an element, the frame finds the target itself.
        #expect(PageAction.answer(click.input(element: nil))?["target"]?["match"] == .string("Accept"))
        #expect(PageAction.answer(click.input(element: nil))?["phase"] == nil)

        let locate = try #require(PageAction.answer(PageAction.locateInput(PageTarget(match: "Email", editable: true))))
        #expect(locate["action"] == .string("find") && locate["limit"] == .number(1) && locate["editable"] == .bool(true))
        let reveal = try #require(PageAction.answer(PageAction.revealInput(child: 2, point: PagePoint(x: 10.5, y: 20))))
        #expect(reveal["child"] == .number(2) && reveal["x"] == .number(10.5) && reveal["y"] == .number(20))
        #expect(PageAction.answer(PageAction.confirmInput(token: "abc"))?["token"] == .string("abc"))
        #expect(PageAction.answer(PageAction.layoutInput)?["action"] == .string("layout"))
    }

    @Test func scrollDirections() throws {
        #expect(try input(action(.pageScroll))["direction"] == .string("down"))
        #expect(try input(action(.pageScroll, ["direction": .string("TOP")]))["direction"] == .string("top"))
        // An element without a direction is brought into view.
        let intoView = try input(action(.pageScroll, ["ref": .string("e1")]))
        #expect(intoView["direction"] == nil && intoView["target"]?["ref"] == .string("e1"))
        #expect(throws: CommandError.self) { try action(.pageScroll, ["direction": .string("sideways")]) }
        #expect(throws: CommandError.self) { try action(.pageScroll, ["amount": .integer(-5)]) }
    }

    @Test func otherCommandsAreNotPageActions() throws {
        #expect(try PageAction(CommandInvocation(.pageRead)) == nil)
        #expect(try PageAction(CommandInvocation(.pageSnapshot)) == nil)
        #expect(try PageAction(CommandInvocation(.pageScreenshot)) == nil)
    }

    @Test func readsTheScriptsAnswer() throws {
        let ok = try PageAction.result(from: #"{"ok":true,"count":1,"elements":[{"ref":"e1"}]}"#)
        #expect(ok["count"] == .number(1))
        #expect(ok["ok"] == nil)
        #expect(throws: CommandError.unavailable("Ref e9 is gone.")) { try PageAction.result(from: #"{"ok":false,"error":"Ref e9 is gone."}"#) }
        #expect(throws: CommandError.self) { try PageAction.result(from: "") }
    }

    @Test func scriptStaysInItsWorldAndKeepsPasswords() {
        let script = PageAction.script
        #expect(script.contains("JSON.parse(input)"))
        #expect(script.contains("globalThis.__koruAgent"))
        #expect(script.contains("type === 'password'"))
        #expect(script.contains("shadowRoot"))
        #expect(script.contains("isTrusted"))
        #expect(PageFrames.helloScript.contains("messageHandlers.\(PageFrames.messageName).postMessage"))
    }

    @Test func screenshotsTravelAsMCPImages() throws {
        let image = CommandImage(data: Data([0xFF, 0xD8, 0xFF]), mimeType: "image/jpeg")
        let data = MCPServer().response(to: .number(3), result: .success(CommandResult("{}", images: [image])))
        let value = try JSONDecoder().decode(JSONValue.self, from: data)
        guard case .array(let content)? = value["result"]?["content"] else { Issue.record("no content"); return }
        #expect(content.count == 2)
        #expect(content[1]["type"] == .string("image"))
        #expect(content[1]["mimeType"] == .string("image/jpeg"))
        #expect(content[1]["data"] == .string("/9j/"))
    }

    @Test func screenshotToolIsReadOnly() throws {
        let tool = MCPServer().tool(try #require(CommandCatalog().descriptor(.pageScreenshot)))
        #expect(tool["annotations"]?["readOnlyHint"] == .bool(true))
        let click = MCPServer().tool(try #require(CommandCatalog().descriptor(.pageClick)))
        #expect(click["annotations"]?["readOnlyHint"] == .bool(false))
        #expect(click["annotations"]?["destructiveHint"] == .bool(false))
        #expect(click["annotations"]?["openWorldHint"] == .bool(true))
    }

    @Test func commandLineNamesScreenshotFiles() {
        let date = Date(timeIntervalSince1970: 0)
        let name = CommandLineInput.imageFileName(for: .pageScreenshot, image: CommandImage(data: Data(), mimeType: "image/jpeg"), at: date)
        #expect(name == "koru-page.screenshot-19700101-000000.jpg")
    }
}
