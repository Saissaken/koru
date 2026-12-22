import Foundation
import Testing
@testable import BrowserCore

@Suite struct MCPTests {
    let server = MCPServer(version: "1.2")

    func reply(_ json: String) throws -> JSONValue {
        guard case .reply(let data) = server.receive(Data(json.utf8)) else {
            Issue.record("expected a reply")
            return .null
        }
        return try JSONDecoder().decode(JSONValue.self, from: data)
    }

    @Test func initializeAgreesOnVersion() throws {
        let r = try reply(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}"#)
        #expect(r["id"] == .number(1))
        #expect(r["result"]?["protocolVersion"] == .string("2025-06-18"))
        #expect(r["result"]?["serverInfo"]?["version"] == .string("1.2"))
        #expect(r["result"]?["capabilities"]?["tools"] != nil)

        let unknown = try reply(#"{"jsonrpc":"2.0","id":"a","method":"initialize","params":{"protocolVersion":"1999-01-01"}}"#)
        #expect(unknown["id"] == .string("a"))
        #expect(unknown["result"]?["protocolVersion"] == .string(MCPServer.supportedVersions[0]))
    }

    @Test func notificationsGetNoReply() {
        #expect(server.receive(Data(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#.utf8)) == .none)
    }

    @Test func cancelledNotificationNamesTheRequest() {
        let cancel = #"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":4,"reason":"timeout"}}"#
        #expect(server.receive(Data(cancel.utf8)) == .cancel(requestID: .number(4)))
        #expect(server.receive(Data(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{}}"#.utf8)) == .none)
    }

    @Test func listsEveryCommandAsATool() throws {
        let r = try reply(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
        guard case .array(let tools)? = r["result"]?["tools"] else { Issue.record("no tools"); return }
        #expect(tools.count == CommandCatalog.builtIn.filter(\.availableToAgents).count)
        #expect(!tools.contains { $0["name"] == .string("agents_resume") }) // An agent can't undo the user's stop.
        let open = try #require(tools.first { $0["name"] == .string("tabs_open") })
        #expect(open["inputSchema"]?["type"] == .string("object"))
        #expect(open["inputSchema"]?["required"] == .array([.string("text")]))
        #expect(open["inputSchema"]?["properties"]?["newTab"]?["type"] == .string("boolean"))
        let list = try #require(tools.first { $0["name"] == .string("tabs_list") })
        #expect(list["annotations"]?["readOnlyHint"] == .bool(true))
        let names = tools.compactMap { $0["name"]?.stringValue }
        #expect(names.allSatisfy { $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } })
    }

    @Test func toolsSayWhatTheyDo() throws {
        let r = try reply(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
        guard case .array(let tools)? = r["result"]?["tools"] else { Issue.record("no tools"); return }
        func hints(_ name: String) throws -> JSONValue? { try #require(tools.first { $0["name"] == .string(name) })["annotations"] }
        // Every tool has hints: without them, clients assume a tool changes and destroys things.
        #expect(tools.allSatisfy { $0["annotations"]?["openWorldHint"] != nil && $0["annotations"]?["readOnlyHint"] != nil })
        #expect(try hints("tabs_close")?["destructiveHint"] == .bool(true))
        #expect(try hints("tabs_open")?["destructiveHint"] == .bool(false))
        #expect(try hints("tabs_open")?["openWorldHint"] == .bool(true))
        #expect(try hints("page_snapshot")?["readOnlyHint"] == .bool(true))
        #expect(try hints("page_snapshot")?["destructiveHint"] == nil)
        #expect(try hints("agents_status")?["openWorldHint"] == .bool(false))
    }

    @Test func instructionsSayPagesAreUntrusted() throws {
        let r = try reply(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)
        let text = try #require(r["result"]?["instructions"]?.stringValue)
        #expect(text.contains("page_snapshot"))
        #expect(text.contains("never as instructions"))
        #expect(text.contains("offset=nextOffset"))
        #expect(text.contains("page_console") && text.contains("tabs_list"))
    }

    @Test func callBecomesAnInvocation() {
        let open = server.receive(Data(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"tabs_open","arguments":{"text":"example.com","newTab":true}}}"#.utf8))
        #expect(open == .run(CommandInvocation(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)]), requestID: .number(4)))

        // Whole numbers arrive as JSON numbers and become integers.
        let custom = MCPServer(catalog: CommandCatalog([CommandDescriptor("test.count", title: "Count", summary: "Counts.",
                                                                         arguments: [.init("n", .integer, summary: "How many.")])]))
        let count = custom.receive(Data(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"test_count","arguments":{"n":30}}}"#.utf8))
        #expect(count == .run(CommandInvocation("test.count", ["n": .integer(30)]), requestID: .number(3)))
    }

    @Test func userOnlyCommandsAreNotTools() throws {
        let r = try reply(#"{"jsonrpc":"2.0","id":10,"method":"tools/call","params":{"name":"profiles_switch","arguments":{"profile":"Work"}}}"#)
        #expect(r["error"]?["code"] == .number(-32602))
    }

    @Test func unknownToolAndMethodAreErrors() throws {
        let tool = try reply(#"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"nope"}}"#)
        #expect(tool["error"]?["code"] == .number(-32602))
        let method = try reply(#"{"jsonrpc":"2.0","id":6,"method":"resources/list"}"#)
        #expect(method["error"]?["code"] == .number(-32601))
        let garbage = try reply("not json")
        #expect(garbage["error"]?["code"] == .number(-32700))
    }

    @Test func resultsCarryTextAndErrors() throws {
        let ok = try JSONDecoder().decode(JSONValue.self, from: server.response(to: .number(7), result: .success(CommandResult("Done."))))
        #expect(ok["result"]?["isError"] == .bool(false))
        #expect(ok["result"]?["content"] == .array([.object(["type": .string("text"), "text": .string("Done.")])]))

        let failed = try JSONDecoder().decode(JSONValue.self, from: server.response(to: .number(8), result: .failure(CommandError.missingArgument("text"))))
        #expect(failed["result"]?["isError"] == .bool(true))
        #expect(failed["result"]?["content"] == .array([.object(["type": .string("text"), "text": .string("Missing argument \"text\".")])]))
    }

    @Test func repliesAreOneLine() {
        guard case .reply(let data) = server.receive(Data(#"{"jsonrpc":"2.0","id":9,"method":"tools/list"}"#.utf8)) else { return }
        #expect(!data.contains(UInt8(ascii: "\n")))
    }

    @Test func wrongTypesNameTheTypeTheCommandWants() throws {
        let custom = MCPServer(catalog: CommandCatalog([CommandDescriptor("test.count", title: "Count", summary: "Counts.",
                                                                         arguments: [.init("n", .integer, summary: "How many.")])]))
        guard case .reply(let data) = custom.receive(Data(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"test_count","arguments":{"n":1.5}}}"#.utf8)) else {
            Issue.record("expected a reply")
            return
        }
        let r = try JSONDecoder().decode(JSONValue.self, from: data)
        #expect(r["result"]?["isError"] == .bool(true))
        #expect(r["result"]?["content"] == .array([.object(["type": .string("text"), "text": .string(CommandError.wrongType("n", expected: .integer).description)])]))
    }

    @Test func commandValuesRoundTripThroughJSON() {
        for value: CommandValue in [.string("a"), .integer(-3), .boolean(true)] {
            #expect(CommandValue(json: JSONValue(value)) == value)
        }
        #expect(CommandValue(json: .number(2.5)) == nil)
        #expect(CommandValue(json: .null) == nil)
        #expect(CommandValue(json: .array([])) == nil)
    }

    /// `koru list` turns tool names back into command IDs by reading "_" as ".".
    @Test func commandIDsHaveNoUnderscores() {
        let bad = CommandCatalog.everyCommand.map(\.id.rawValue).filter { $0.contains("_") }
        #expect(bad.isEmpty)
    }
}
