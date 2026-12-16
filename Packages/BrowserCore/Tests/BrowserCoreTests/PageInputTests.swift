import Foundation
import Testing
@testable import BrowserCore

@Suite struct PageInputTests {
    func invocation(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) throws -> CommandInvocation {
        let invocation = CommandInvocation(id, arguments)
        _ = try CommandCatalog().validate(invocation)
        return invocation
    }

    func input(_ action: PageAction?) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(try #require(action).input.utf8))
    }

    @Test func waitAndPressAreAgentTools() throws {
        for id in [CommandID.pageWait, .pagePress] {
            let descriptor = try #require(CommandCatalog().descriptor(id))
            #expect(descriptor.availableToAgents)
            #expect(!descriptor.showsInCommandBar)
            #expect(descriptor.arguments.contains { $0.name == "id" && !$0.isRequired })
        }
        let wait = MCPServer().tool(try #require(CommandCatalog().descriptor(.pageWait)))
        #expect(wait["annotations"]?["readOnlyHint"] == .bool(true))
    }

    // MARK: Keys

    @Test func readsNamedKeysTheWayTheWebNamesThem() throws {
        let enter = try #require(PageKey(parsing: "Enter"))
        #expect(enter.key == "Enter" && enter.code == "Enter" && enter.keyCode == 13)
        #expect(PageKey(parsing: "return")?.key == "Enter")
        #expect(PageKey(parsing: "esc")?.key == "Escape")
        #expect(PageKey(parsing: "down")?.key == "ArrowDown")
        #expect(PageKey(parsing: "ArrowLeft")?.keyCode == 37)
        #expect(PageKey(parsing: "pagedown")?.key == "PageDown")
        // On the web Delete deletes forward and Backspace backward.
        #expect(PageKey(parsing: "Delete")?.keyCode == 46)
        #expect(PageKey(parsing: "Backspace")?.keyCode == 8)
        let space = try #require(PageKey(parsing: "Space"))
        #expect(space.key == " " && space.code == "Space" && space.keyCode == 32)
        #expect(PageKey(parsing: "F5")?.keyCode == 116)
    }

    @Test func readsCharactersAndModifiers() throws {
        let a = try #require(PageKey(parsing: "cmd+a"))
        #expect(a.key == "a" && a.code == "KeyA" && a.keyCode == 65 && a.command && !a.shift)
        #expect(!a.isCharacter)
        let capital = try #require(PageKey(parsing: "A"))
        #expect(capital.key == "A" && capital.shift && capital.isCharacter)
        let back = try #require(PageKey(parsing: "shift+tab"))
        #expect(back.key == "Tab" && back.shift)
        #expect(back.text == "shift+Tab")
        let digit = try #require(PageKey(parsing: "ctrl+opt+1"))
        #expect(digit.code == "Digit1" && digit.keyCode == 49 && digit.control && digit.option)
        #expect(PageKey(parsing: "+")?.key == "+")
        #expect(PageKey(parsing: "shift++")?.key == "+")
        #expect(PageKey(parsing: "meta+k")?.command == true)
        #expect(PageKey(parsing: "Space")?.text == "Space")
    }

    @Test func refusesWhatIsntAKey() {
        #expect(PageKey(parsing: "") == nil)
        #expect(PageKey(parsing: "hyper+a") == nil)
        #expect(PageKey(parsing: "Enterr") == nil)
        #expect(PageKey(parsing: "cmd+") == nil)
    }

    @Test func pressBecomesAnAction() throws {
        let press = try #require(try PageAction(invocation(.pagePress, ["key": .string("Enter"), "ref": .string("f2:e3")])))
        #expect(press == .press(try #require(PageKey(parsing: "Enter")), target: PageTarget(ref: "f2:e3")))
        #expect(press.mayNavigate)
        let sent = try input(press)
        #expect(sent["action"] == .string("press"))
        #expect(sent["key"]?["key"] == .string("Enter"))
        #expect(sent["key"]?["keyCode"] == .number(13))
        #expect(sent["target"]?["ref"] == .string("f2:e3"))

        let focused = try #require(try PageAction(invocation(.pagePress, ["key": .string("Escape")])))
        #expect(focused == .press(try #require(PageKey(parsing: "Escape")), target: nil))
        #expect(!focused.mayNavigate)
        #expect(try input(focused)["target"] == nil)

        #expect(throws: CommandError.self) { try PageAction(invocation(.pagePress, ["key": .string("nope")])) }
        #expect(throws: CommandError.missingArgument("key")) { try PageAction(CommandInvocation(.pagePress, ["key": .string(" ")])) }
        #expect(throws: CommandError.self) { try PageAction(invocation(.pagePress, ["key": .string("Tab"), "ref": .string("f:e3")])) }
    }

    @Test func commandLineFillsTheKey() throws {
        let invocation = try CommandLineInput.invocation(["page.press", "Enter"])
        #expect(invocation.string("key") == "Enter")
    }

    // MARK: Waiting

    @Test func waitDefaultsAndLimits() throws {
        let settle = try #require(try PageWait(invocation(.pageWait)))
        #expect(settle.isSettle && !settle.gone)
        #expect(settle.timeout == .seconds(PageWait.defaultTimeout))
        #expect(settle.probeInput == PageAction.quietInput)

        let text = try #require(try PageWait(invocation(.pageWait, ["text": .string(" Signed in "), "timeout": .integer(30)])))
        #expect(text.target == PageTarget(match: "Signed in"))
        #expect(text.timeout == .seconds(30))
        #expect(text.probeInput == PageAction.locateInput(PageTarget(match: "Signed in")))

        #expect(throws: CommandError.self) { try PageWait(invocation(.pageWait, ["timeout": .integer(0)])) }
        #expect(throws: CommandError.self) { try PageWait(invocation(.pageWait, ["timeout": .integer(31)])) }
        #expect(throws: CommandError.self) { try PageWait(invocation(.pageWait, ["gone": .boolean(true)])) }
        #expect(try PageWait(CommandInvocation(.pageRead)) == nil)
        #expect(try PageAction(CommandInvocation(.pageWait)) == nil)
    }

    @Test func waitIsMetByWhatThePageFound() throws {
        let found: JSONValue = .object(["count": .number(1), "elements": .array([.object(["ref": .string("e4")])])])
        let none: JSONValue = .object(["count": .number(0), "elements": .array([])])
        let appear = PageWait(target: PageTarget(selector: ".done"))
        #expect(appear.isMet(byFind: found))
        #expect(!appear.isMet(byFind: none))
        let leave = PageWait(target: PageTarget(match: "Loading"), gone: true)
        #expect(leave.isMet(byFind: none))
        #expect(!leave.isMet(byFind: found))
    }

    @Test func settlesOnlyWhenLoadedAndQuiet() {
        func answer(_ ready: Bool, _ quiet: Int) -> JSONValue {
            .object(["ok": .bool(true), "ready": .bool(ready), "quietFor": .number(Double(quiet))])
        }
        #expect(PageWait.isSettled(answer(true, 800)))
        #expect(!PageWait.isSettled(answer(true, 100)))
        #expect(!PageWait.isSettled(answer(false, 5000)))
        #expect(!PageWait.isSettled(.object(["ok": .bool(false), "error": .string("x")])))
        #expect(!PageWait.isSettled(nil))
    }

    @Test func timeoutsSayWhatDidntHappen() {
        #expect(PageWait(target: PageTarget(match: "Done")).timedOut(after: 10).contains("\"Done\" didn't show"))
        #expect(PageWait(target: PageTarget(selector: "#spinner"), gone: true).timedOut(after: 5).contains("selector #spinner is still"))
        #expect(PageWait().timedOut(after: 10).contains("still loading"))
    }

    @Test func scriptKnowsTheNewActions() {
        #expect(PageAction.script.contains("case 'press'"))
        #expect(PageAction.script.contains("case 'quiet'"))
        #expect(PageAction.script.contains("requestSubmit"))
        #expect(PageAction.quietInput.contains("\"quiet\""))
    }
}
