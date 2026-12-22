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
        activity.record("Claude")
        activity.adopt(a)
        activity.adopt(b)
        #expect(activity.focus == b)
        activity.keep(only: [a])
        #expect(activity.tabs == [a] && activity.focus == nil)
    }

    @Test func agentsUseOnlyTheirTabsAndSharedOnes() {
        var activity = AgentActivity()
        let own = UUID(), shared = UUID(), users = UUID()
        activity.record("Claude")
        activity.adopt(own)
        activity.share(shared)
        #expect(activity.mayUse(own) && activity.mayUse(shared))
        #expect(!activity.mayUse(users), "the user's other tabs stay out of reach")
        activity.unshare(own)
        activity.unshare(shared)
        #expect(!activity.mayUse(own) && !activity.mayUse(shared) && activity.focus == nil)
        activity.share(users)
        activity.keep(only: [])
        #expect(activity.sharedTabs.isEmpty, "a closed tab is no longer shared")
    }

    @Test func onlyTheUserSharesTabs() {
        let catalog = CommandCatalog()
        #expect(catalog.descriptor(.agentsShareTab)?.availableToAgents == false)
        #expect(catalog.descriptor(.agentsUnshareTab)?.availableToAgents == false)
    }

    /// Zoom and favorites are the user's choice: agents don't see them as tools at all.
    @Test func zoomAndFavoritesAreNotAgentTools() {
        let catalog = CommandCatalog()
        for id: CommandID in [.pageZoomIn, .pageZoomOut, .pageActualSize, .favoritesToggle] {
            #expect(catalog.descriptor(id)?.availableToAgents == false, "\(id)")
        }
    }

    @Test func eachConnectionHasItsOwnTab() {
        var activity = AgentActivity()
        let now = Date(timeIntervalSince1970: 1000)
        let first = AgentID("Claude Code", connection: UUID()), second = AgentID("Claude Code", connection: UUID())
        let a = UUID(), b = UUID()
        activity.record(first, now: now)
        activity.adopt(a, by: first)
        activity.record(second, now: now.addingTimeInterval(1))
        activity.adopt(b, by: second)
        // The second agent's tabs_open doesn't move the first agent.
        #expect(activity.focus(for: first) == a)
        #expect(activity.focus(for: second) == b)
        #expect(activity.focus == b) // Follow shows the agent that acted last.
        #expect(activity.tabs == [a, b] && activity.focusedTabs == [a, b])

        let working = activity.activeAgents(now: now.addingTimeInterval(2))
        #expect(working.map(\.tab) == [b, a])
        #expect(activity.activeAgents(now: now.addingTimeInterval(AgentActivity.workingWindow + 2)).isEmpty)
        activity.isPaused = true
        #expect(activity.activeAgents(now: now.addingTimeInterval(2)).isEmpty)
    }

    @Test func pagesOpenedFromAnAgentsTabAreItsOwn() {
        var activity = AgentActivity()
        let first = AgentID("Codex", connection: UUID()), second = AgentID("Claude", connection: UUID())
        let a = UUID(), b = UUID(), popup = UUID()
        activity.record(first)
        activity.adopt(a, by: first)
        activity.record(second)
        activity.adopt(b, by: second)
        activity.adopt(popup, openedFrom: a)
        #expect(activity.focus(for: first) == popup)
        #expect(activity.focus(for: second) == b)
    }

    @Test func aClosedConnectionIsForgotten() {
        var activity = AgentActivity()
        let now = Date(timeIntervalSince1970: 1000)
        let first = AgentID("Codex", connection: UUID()), second = AgentID("Claude", connection: UUID())
        let a = UUID(), b = UUID()
        activity.record(first, now: now)
        activity.adopt(a, by: first)
        activity.record(second, now: now.addingTimeInterval(1))
        activity.adopt(b, by: second)
        activity.forget(second)
        #expect(activity.focus(for: second) == nil)
        #expect(activity.latest == first && activity.focus == a)
        #expect(activity.tabs == [a, b]) // Its tabs stay, with their badge.
        #expect(activity.activeAgents(now: now.addingTimeInterval(2)).map(\.client) == ["Codex"])
    }

    @Test func aNewConnectionPicksUpWhereItsAppLeftOff() {
        // Each `koru` command is a connection of its own.
        var activity = AgentActivity()
        let first = AgentID("Terminal", connection: UUID())
        let tab = UUID()
        activity.record(first)
        activity.adopt(tab, by: first)
        activity.forget(first)
        let next = AgentID("Terminal", connection: UUID())
        activity.record(next)
        #expect(activity.focus(for: next) == tab)
        // Another app doesn't get it.
        let other = AgentID("Codex", connection: UUID())
        activity.record(other)
        #expect(activity.focus(for: other) == nil)
    }

    @Test func sourceNamesTheAgent() {
        let connection = UUID()
        #expect(CommandSource.agent("Codex", connection: connection).agentID == AgentID("Codex", connection: connection))
        #expect(CommandSource.agent("Codex").agentID == AgentID("Codex"))
        #expect(CommandSource.user.agentID == nil)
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
