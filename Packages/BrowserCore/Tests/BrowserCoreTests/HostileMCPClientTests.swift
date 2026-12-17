import Foundation
import Testing
@testable import BrowserCore

/// Exploit attempts against the agent surface, as a hostile MCP client, a web page posting to
/// 127.0.0.1 or a prompt-injected agent would make them. Every one must be refused.
@Suite struct HostileMCPClientTests {
    let catalog = CommandCatalog()
    let server = MCPServer()

    // MARK: Agents reaching user-only behavior through keys

    func keyCommand(_ id: CommandID, _ arguments: [String: CommandValue]) -> CommandInvocation {
        CommandInvocation(id, arguments)
    }

    @Test func agentKeysCarryNoArguments() {
        // A key runs as the user, with the user's rules: tabs.new opens file: and data: addresses
        // for the user, never for agents. Bound to a key, it would open ~/Downloads for the agent to read.
        let file = "file:///Users/me/Downloads/notes.txt"
        guard case .url(let url)? = AddressInput.resolve(file) else {
            Issue.record("A typed file address opens for the user")
            return
        }
        #expect(url.isFileURL && !SiteAddress.isAllowedForAgents(url))
        let attempts: [[String: CommandValue]] = [
            ["command": .string("tabs.new"), "key": .string("cmd+opt+o"), "arguments": .string(#"{"text":"\#(file)"}"#)],
            ["command": .string("tabs.open"), "key": .string("cmd+opt+o"), "arguments": .string(#"{"text":"data:text/html,<h1>Sign in</h1>"}"#)],
            ["command": .string("page.savePDF"), "key": .string("cmd+opt+o"), "arguments": .string(#"{"path":"/tmp/x.pdf"}"#)],
            ["command": .string("tabs.new"), "key": .string("cmd+opt+o"), "arguments": .string("[1]")],
        ]
        for arguments in attempts {
            #expect(catalog.agentShortcutRefusal(keyCommand(.shortcutsSet, arguments)) != nil, "\(arguments)")
        }
    }

    @Test func agentKeysTakeNothingFromTheUser() {
        // ⌘T taken over silently would run the agent's choice on the user's next press.
        let takeOver = keyCommand(.shortcutsSet, ["command": .string("tabs.copyLink"), "key": .string("cmd+t"), "takeOver": .boolean(true)])
        #expect(catalog.agentShortcutRefusal(takeOver) != nil)
        #expect(catalog.agentShortcutRefusal(CommandInvocation(.shortcutsReset)) != nil)
        for id: CommandID in [.agentsShareSignIn, .agentsResume, .importChrome, .settingsOpen, .downloadsOpen] {
            for command: CommandID in [.shortcutsSet, .shortcutsRemove, .shortcutsReset] {
                let invocation = keyCommand(command, ["command": .string(id.rawValue), "key": .string("cmd+opt+k")])
                #expect(catalog.agentShortcutRefusal(invocation) != nil, "\(command) \(id)")
            }
        }
        // What stays open to agents: a free key for a plain command they may run.
        let plain = keyCommand(.shortcutsSet, ["command": .string("tabs.copyLink"), "key": .string("cmd+opt+k")])
        #expect(catalog.agentShortcutRefusal(plain) == nil)
        #expect(catalog.agentShortcutRefusal(keyCommand(.shortcutsRemove, ["command": .string("tabs.copyLink")])) == nil)
        #expect(catalog.agentShortcutRefusal(CommandInvocation(.tabsList)) == nil)
    }

    // MARK: The agent port: a web page's request is not a hello

    @Test func aWebPagesRequestIsNoHello() {
        var framer = AgentBridge.LineFramer()
        let post = "POST / HTTP/1.1\r\nHost: 127.0.0.1:47821\r\nContent-Type: text/plain\r\n\r\n\n{\"pair\":\"Claude\"}\n"
        let lines = framer.append(Data(post.utf8))
        #expect(lines.first.map(AgentBridge.looksLikeHello) == false)
        #expect(!AgentBridge.looksLikeHello(Data()))
        #expect(!AgentBridge.looksLikeHello(Data(" {\"token\":\"x\"}".utf8)))
        #expect(AgentBridge.looksLikeHello(Data(#"{"token":"x"}"#.utf8)))
    }

    @Test func framerReadsEachByteOnce() {
        var framer = AgentBridge.LineFramer()
        // A flood of empty lines used to copy the rest of the buffer once per line.
        #expect(framer.append(Data(repeating: UInt8(ascii: "\n"), count: 512 * 1024)).isEmpty)
        #expect(framer.pendingCount == 0)
        #expect(framer.append(Data("{\"a\":".utf8)).isEmpty)
        #expect(framer.pendingCount == 5)
        #expect(framer.append(Data("1}\n\n{}\npart".utf8)) == [Data("{\"a\":1}".utf8), Data("{}".utf8)])
        #expect(framer.pendingCount == 4)
    }

    // MARK: HTTP the tunnel's server must refuse

    func status(_ text: String, maxBody: Int = 4096) -> Int? {
        status(Data(text.utf8), maxBody: maxBody)
    }

    func status(_ data: Data, maxBody: Int = 4096) -> Int? {
        if case .invalid(let response) = HTTPParser.parse(data, maxBodySize: maxBody) { return response.status }
        return nil
    }

    @Test func refusesSmugglingShapes() {
        // A bare LF hides a second header from a reader that wants CRLF.
        #expect(status("POST / HTTP/1.1\r\nX: a\nTransfer-Encoding: chunked\r\nContent-Length: 4\r\n\r\nabcd") == 400)
        #expect(status("POST / HTTP/1.1\r\nX: a\rContent-Length: 4\r\n\r\nabcd") == 400)
        #expect(status("POST / HTTP/1.1\r\nX: a\u{0}b\r\nContent-Length: 4\r\n\r\nabcd") == 400)
        #expect(status("POST / HTTP/1.1\r\nContent-Length : 4\r\n\r\nabcd") == 400)
        #expect(status("POST / HTTP/1.1\r\nContent/Length: 4\r\n\r\nabcd") == 400)
        #expect(status("POST / HTTP/1.1\r\nC\u{F6}ntent-Length: 4\r\n\r\nabcd") == 400)
        #expect(status("POST / HTTP/1.1\r\nHost: a\r\n folded: yes\r\n\r\n") == 400)
        #expect(status("POST / HTTP/1.1\r\nContent-Length: 4\r\nContent-Length: 4\r\n\r\nabcd") == 400)
        #expect(status("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n") == 501)
        for length in ["+4", "0x4", "4.0", "99999999999999999999", " "] {
            #expect(status("POST / HTTP/1.1\r\nContent-Length: \(length)\r\n\r\nabcd") == 400, "\(length)")
        }
    }

    @Test func refusesOddRequestLines() {
        #expect(status("POST http://evil.example/ HTTP/1.1\r\n\r\n") == 400)
        #expect(status("POST / HTTP/2.0\r\n\r\n") == 400)
        #expect(status("POST  / HTTP/1.1\r\n\r\n") == 400)
        #expect(status(Data([0x50, 0xFF, 0x20, 0x2F, 0x20]) + Data("HTTP/1.1\r\n\r\n".utf8)) == 400)
        #expect(status("\r\n\r\n") == 400)
    }

    @Test func refusesBodiesOfTinyChunks() {
        // Each read decodes the body again from its start: one-byte chunks would cost time squared.
        let tiny = String(repeating: "1\r\na\r\n", count: HTTPParser.maxChunks + 1)
        #expect(status("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n\(tiny)0\r\n\r\n", maxBody: 1 << 20) == 413)
        let fine = String(repeating: "1\r\na\r\n", count: HTTPParser.maxChunks)
        let raw = Data("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n\(fine)0\r\n\r\n".utf8)
        guard case .request(let request, _) = HTTPParser.parse(raw, maxBodySize: 1 << 20) else {
            Issue.record("A body of \(HTTPParser.maxChunks) chunks is read")
            return
        }
        #expect(request.body.count == HTTPParser.maxChunks)
        #expect(status("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n100000000\r\n") == 400)
    }

    @Test func remoteRefusesNearMisses() {
        var access = RemoteAccess()
        let now = Date()
        let secret = access.start(now: now).token
        let ping = Data(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"#.utf8)
        func answer(_ target: String, origin: String? = nil) -> Int? {
            let headers = origin.map { ["origin": $0] } ?? [:]
            let request = HTTPRequest(method: "POST", target: target, headers: headers, body: ping)
            if case .respond(let response) = RemoteMCP.handle(request, access: access, mcp: server, now: now) { return response.status }
            return nil
        }
        for target in ["/\(secret)x/mcp", "/\(secret.dropLast())/mcp", "/\(secret)/mcp/../x", "/?\(secret)", "//\(secret)/mcp", "/\(secret.uppercased())/mcp"] {
            #expect(answer(target) == 404, "\(target)")
        }
        for origin in ["null", "https://chatgpt.com.evil.example", "http://chatgpt.com", "https://evilchatgpt.com"] {
            #expect(answer("/\(secret)/mcp", origin: origin) == 403, "\(origin)")
        }
        #expect(answer("/\(secret)/mcp") == 200)
    }

    // MARK: JSON-RPC

    func error(_ json: String) throws -> JSONValue? {
        try error(Data(json.utf8))
    }

    func error(_ data: Data) throws -> JSONValue? {
        guard case .reply(let reply) = server.receive(data) else { return nil }
        return try JSONDecoder().decode(JSONValue.self, from: reply)["error"]
    }

    @Test func refusesMalformedMessages() throws {
        let batch = #"[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","id":2,"method":"tools/list"}]"#
        for message in [batch, "", "null", "\"ping\"", "{", #"{"id":1,"method":"ping""#] {
            #expect(try error(message)?["code"] == .number(-32700), "\(message)")
        }
        // Nested far past any real message: refused before the recursive decoder sees it.
        let deep = Data(repeating: UInt8(ascii: "["), count: 200_000)
        #expect(try error(deep)?["code"] == .number(-32700))
        let deepObject = String(repeating: #"{"a":"#, count: MCPServer.maxNesting + 1) + "1" + String(repeating: "}", count: MCPServer.maxNesting + 1)
        #expect(try error(deepObject)?["code"] == .number(-32700))
        // Brackets inside strings don't count.
        let quoted = String(repeating: "[", count: 1000)
        guard case .reply(let pong) = server.receive(Data(#"{"jsonrpc":"2.0","id":1,"method":"ping","params":{"x":"\#(quoted)\"\\"}}"#.utf8)) else {
            Issue.record("A ping with brackets in a string gets its answer")
            return
        }
        #expect(try JSONDecoder().decode(JSONValue.self, from: pong)["result"] == .object([:]))
    }

    @Test func oddIDsAndNumbersDontCrash() throws {
        #expect(server.receive(Data(#"{"jsonrpc":"2.0","id":null,"method":"tools/list"}"#.utf8)) == .none)
        #expect(server.receive(Data(#"{"jsonrpc":"2.0","id":1,"method":5}"#.utf8)) == .none)
        for id in [#"{"a":[1,2]}"#, "1e300", "-0", "1.5", #""\u0000""#] {
            guard case .reply(let data) = server.receive(Data(#"{"jsonrpc":"2.0","id":\#(id),"method":"ping"}"#.utf8)) else {
                Issue.record("id \(id) gets an answer")
                continue
            }
            #expect(try JSONDecoder().decode(JSONValue.self, from: data)["result"] != nil)
        }
        for value in ["1e300", "-1e300", "1.5", "[1]", #"{"a":1}"#, "1e15"] {
            let call = #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"page_read","arguments":{"maxChars":\#(value)}}}"#
            guard case .reply(let data) = server.receive(Data(call.utf8)) else {
                Issue.record("maxChars \(value) is refused before anything runs")
                continue
            }
            #expect(try JSONDecoder().decode(JSONValue.self, from: data)["result"]?["isError"] == .bool(true), "\(value)")
        }
    }

    /// A container tab opens with the container's sign-ins in the user's profile, outside the
    /// agent's profile and its http-only rule; profile order and the downloads list are the user's.
    @Test func agentsCantOpenContainerTabsOrReorderProfiles() throws {
        for id: CommandID in [.tabsOpenInContainer, .profilesMove, .downloadsClear] {
            #expect(try #require(catalog.descriptor(id)).availableToAgents == false, "\(id)")
        }
    }

    @Test func userOnlyCommandsAreNoTools() throws {
        let userOnly = catalog.descriptors.filter { !$0.availableToAgents }
        #expect(!userOnly.isEmpty)
        for descriptor in userOnly {
            #expect(server.commandID(forTool: MCPServer.toolName(descriptor.id)) == nil, "\(descriptor.id)")
            let call = #"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"\#(MCPServer.toolName(descriptor.id))"}}"#
            #expect(try error(call)?["code"] == .number(-32602), "\(descriptor.id)")
        }
        // Not by its dotted id, its case changed, or a name with extra text either.
        for name in ["agents.shareSignIn", "AGENTS_SHARESIGNIN", "agents_shareSignIn ", "tabs_list agents_resume", ""] {
            #expect(try error(#"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"\#(name)"}}"#)?["code"] == .number(-32602))
        }
        #expect(try error(#"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":["agents_resume"]}"#)?["code"] == .number(-32602))
    }

    // MARK: Paths

    let downloads = URL(fileURLWithPath: "/Users/me/Downloads", isDirectory: true)

    func agentPDF(_ path: String, existing: Set<String> = []) throws -> URL {
        try PDFExport.destination(path: path, title: "", downloads: downloads, onlyInDownloads: true) { existing.contains($0.path) }
    }

    @Test func agentPDFPathsStayInDownloads() {
        let escapes = [
            "~/../../etc/x", "/Users/me/Downloads/./../Downloads2/x", "../../../../tmp/x", "/Users/me/Library/LaunchAgents/evil.plist",
            "evil.command\u{0}", "a\u{0}/../../../x.pdf", "\u{1B}[2J.pdf", "line\nbreak.pdf", ".hidden.pdf",
        ]
        for path in escapes {
            #expect(throws: CommandError.self, "\(path.debugDescription)") { try agentPDF(path) }
        }
    }

    @Test func agentPDFsReplaceNothing() throws {
        let taken: Set<String> = ["/Users/me/Downloads/statement.pdf", "/Users/me/Downloads/statement 2.pdf"]
        #expect(try agentPDF("statement.pdf", existing: taken).path == "/Users/me/Downloads/statement 3.pdf")
        #expect(try agentPDF("/Users/me/Downloads/statement", existing: taken).path == "/Users/me/Downloads/statement 3.pdf")
        // A person who names a file means it.
        let mine = try PDFExport.destination(path: "statement.pdf", title: "", downloads: downloads, onlyInDownloads: false) { taken.contains($0.path) }
        #expect(mine.path == "/Users/me/Downloads/statement.pdf")
    }

    // MARK: The command line and tokens

    @Test func terminalOutputLosesEscapes() {
        let hostile = "Price\u{1B}]52;c;ZXZpbA==\u{07} \u{1B}[2Jok\u{9B}31m\n\tnext"
        #expect(CommandLineInput.terminalSafe(hostile) == "Price]52;c;ZXZpbA== [2Jok31m\n\tnext")
        #expect(CommandLineInput.terminalSafe("Café 東京 ✓") == "Café 東京 ✓")
    }

    @Test func tokensMatchOnlyWhole() {
        var access = AgentAccess()
        let token = access.add(name: "Claude").token
        for guess in ["", String(token.dropLast()), token + "x", token.uppercased() == token ? token.lowercased() : token.uppercased(), " " + token] {
            #expect(access.client(token: guess) == nil, "\(guess)")
        }
        #expect(access.client(token: token)?.name == "Claude")
    }
}
