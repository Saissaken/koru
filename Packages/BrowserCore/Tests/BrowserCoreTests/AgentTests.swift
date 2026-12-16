import Foundation
import Testing
@testable import BrowserCore

@Suite struct AgentActivityTests {
    @Test func workingOnlyRightAfterACommand() {
        var activity = AgentActivity()
        let now = Date(timeIntervalSince1970: 1000)
        #expect(!activity.isWorking(now: now))
        activity.record("Claude", now: now)
        #expect(activity.isWorking(now: now.addingTimeInterval(5)))
        #expect(!activity.isWorking(now: now.addingTimeInterval(AgentActivity.workingWindow + 1)))
        activity.isPaused = true
        #expect(!activity.isWorking(now: now))
        #expect(activity.client == "Claude")
    }

    @Test func forgetsClosedTabs() {
        var activity = AgentActivity()
        let a = UUID(), b = UUID()
        activity.adopt(a)
        activity.adopt(b)
        #expect(activity.focus == b)
        activity.keep(only: [a])
        #expect(activity.tabs == [a] && activity.focus == nil)
    }
}

@Suite struct AgentAccessTests {
    @Test func tokensAreLongRandomAndURLSafe() {
        let a = AgentClient.newToken(), b = AgentClient.newToken()
        #expect(a != b)
        #expect(a.count == 43)
        #expect(a.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
    }

    @Test func findsClientByTokenAndReplacesByName() {
        var access = AgentAccess()
        let first = access.add(name: "Codex")
        let second = access.add(name: "Codex")
        #expect(access.clients.count == 1)
        #expect(access.client(token: first.token) == nil)
        #expect(access.client(token: second.token)?.name == "Codex")
        #expect(access.client(token: "") == nil)
        access.remove(second.id)
        #expect(access.clients.isEmpty)
    }

    @Test func helloRoundTrips() throws {
        let hello = AgentBridge.Hello(token: "abc")
        let data = try JSONEncoder().encode(hello)
        #expect(try JSONDecoder().decode(AgentBridge.Hello.self, from: data) == hello)
        let pair = try JSONDecoder().decode(AgentBridge.Hello.self, from: Data(#"{"pair":"Terminal"}"#.utf8))
        #expect(pair.pair == "Terminal" && pair.token == nil)
    }
}

@Suite struct AgentConfigTests {
    let helper = "/Applications/Koru.app/Contents/Helpers/koru"

    @Test func claudeDesktopKeepsOtherServers() throws {
        let existing = #"{"mcpServers":{"other":{"command":"x"}},"theme":"dark"}"#
        let out = try AgentClientKind.claudeDesktop.updatedConfig(existing, helper: helper, token: "t1")
        let json = try JSONDecoder().decode(JSONValue.self, from: Data(out.utf8))
        #expect(json["theme"] == .string("dark"))
        #expect(json["mcpServers"]?["other"]?["command"] == .string("x"))
        #expect(json["mcpServers"]?["koru"]?["command"] == .string(helper))
        #expect(json["mcpServers"]?["koru"]?["args"] == .array([.string("mcp")]))
        #expect(json["mcpServers"]?["koru"]?["env"]?["KORU_TOKEN"] == .string("t1"))
    }

    @Test func claudeDesktopStartsFromNothing() throws {
        let out = try AgentClientKind.claudeDesktop.updatedConfig(nil, helper: helper, token: "t")
        #expect(out.contains("\"koru\""))
        #expect(throws: (any Error).self) { try AgentClientKind.claudeDesktop.updatedConfig("[1]", helper: helper, token: "t") }
    }

    @Test func codexReplacesItsTable() throws {
        let existing = """
        model = "gpt-5"

        [mcp_servers.koru]
        command = "old"

        [mcp_servers.koru.env]
        KORU_TOKEN = "old"

        [mcp_servers.other]
        command = "y"
        """
        let out = try AgentClientKind.codex.updatedConfig(existing, helper: helper, token: "new")
        #expect(!out.contains("old"))
        #expect(out.contains("model = \"gpt-5\""))
        #expect(out.contains("[mcp_servers.other]\ncommand = \"y\""))
        #expect(out.contains("[mcp_servers.koru]\ncommand = \"\(helper)\"\nargs = [\"mcp\"]\nenv = { KORU_TOKEN = \"new\" }"))
        // Running it twice changes nothing.
        #expect(try AgentClientKind.codex.updatedConfig(out, helper: helper, token: "new") == out)
    }

    @Test func claudeCodeCommandQuotesThePath() {
        let command = AgentClientKind.claudeCode.terminalCommand(helper: "/Apps/My Koru.app/koru", token: "t")
        #expect(command == "claude mcp add --scope user --env KORU_TOKEN=t koru -- '/Apps/My Koru.app/koru' mcp")
    }
}

@Suite struct CommandLineInputTests {
    @Test func parsesTypedArguments() throws {
        let inv = try CommandLineInput.invocation(["tabs.open", "text=example.com", "newTab=true"])
        #expect(inv == CommandInvocation(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)]))
        let minutes = try CommandLineInput.invocation(["settings.hibernation", "minutes=30"])
        #expect(minutes.arguments["minutes"] == .integer(30))
    }

    @Test func stringArgumentsStayStrings() throws {
        // "123" is a valid search, not a number, because `text` is a string.
        let inv = try CommandLineInput.invocation(["tabs.open", "text=123"])
        #expect(inv.arguments["text"] == .string("123"))
    }

    @Test func bareValueFillsTheOnlyRequiredArgument() throws {
        let inv = try CommandLineInput.invocation(["tabs.open", "example.com"])
        #expect(inv.string("text") == "example.com")
        #expect(throws: (any Error).self) { try CommandLineInput.invocation(["page.reload", "oops"]) }
        #expect(throws: (any Error).self) { try CommandLineInput.invocation([]) }
    }
}
