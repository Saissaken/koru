import Foundation
import Testing
@testable import BrowserCore

extension FuzzTests {
    /// What agents and the internet send Koru: HTTP from the tunnel, MCP messages, command arguments.
    @Suite struct FuzzAgentInputTests {
        static let maxBody = 64
        static let toolNames = MCPServer().tools.map { MCPServer.toolName($0.id) }

        // MARK: HTTP

        static func chunked(_ body: String, _ gen: inout FuzzGen) -> String {
            var out = ""
            var rest = Substring(body) // ASCII words: one byte per character
            while !rest.isEmpty {
                let piece = rest.prefix(gen.int(1...rest.count))
                rest = rest.dropFirst(piece.count)
                let ext = gen.chance(20) ? ";ext=1" : ""
                out += String(piece.utf8.count, radix: 16) + ext + "\r\n" + String(piece) + "\r\n"
            }
            let trailer = gen.chance(20) ? "X-Trailer: 1\r\n" : ""
            return out + "0\r\n" + trailer + "\r\n"
        }

        static func request(_ gen: inout FuzzGen) -> Data {
            let method = gen.pick(["POST", "GET", "PUT", "", "P\u{0}ST", "OPTIONS"])
            let target = gen.pick(["/s/mcp", "/", "/s", "*", "http://attacker.example/", "/a?b#c", "/%00"])
            let version = gen.pick(["HTTP/1.1", "HTTP/1.0", "HTTP/2", "HTTP/1.1 ", "http/1.1"])
            let body = gen.chance(60) ? gen.word() + gen.word() : ""
            let isChunked = gen.chance(40)
            var head = method + " " + target + " " + version + "\r\n"
            for _ in 0..<gen.int(0...5) {
                let name = gen.pick(["Content-Length", "content-length", "Transfer-Encoding", "Host", "Connection", "Origin", "X", "Content-Length ", " X", "X\u{0}"])
                let lengths = [String(body.utf8.count), "0", "-1", "+1", "1, 1", "99999999999", " 3 ", "0x1", "\(body.utf8.count)\r"]
                let others = ["chunked", "Chunked", "gzip, chunked", "chunked, chunked", "close", "keep-alive", "https://chatgpt.com", "a\nb"]
                head += name + ":" + gen.pick(name.lowercased().hasPrefix("content-length") ? lengths : others) + "\r\n"
            }
            if isChunked { head += "Transfer-Encoding: chunked\r\n" } else if gen.chance(70) { head += "Content-Length: \(body.utf8.count)\r\n" }
            let framed = isChunked ? chunked(body, &gen) : body
            var bytes = Array((head + "\r\n" + framed).utf8)
            if gen.chance(40) { bytes = gen.mutate(bytes) }
            guard gen.chance(30) else { return Data(bytes) }
            // A slice that doesn't start at 0, like the server's buffer after an earlier request.
            let junk = gen.bytes(gen.int(1...9))
            return Data(junk + bytes)[junk.count...]
        }

        @Test func httpParserFramesRequestsOneWay() {
            Fuzz.run("HTTPParser", corpus: FuzzCorpus.httpRequests.map { Data($0.utf8) }, generate: Self.request) { data, check in
                let outcome = HTTPParser.parse(data, maxBodySize: Self.maxBody)
                switch outcome {
                case .incomplete:
                    break
                case .invalid(let response):
                    check.require([400, 413, 431, 501].contains(response.status), "refused with \(response.status)")
                case .request(let request, let length):
                    check.require(length > 0 && length <= data.count, "took \(length) of \(data.count) bytes")
                    check.require(request.body.count <= Self.maxBody, "body over the limit")
                    check.require(!request.method.isEmpty && request.target.hasPrefix("/") && request.version.hasPrefix("HTTP/1."), "request line")
                    for (name, value) in request.headers {
                        check.require(!name.isEmpty && name == name.lowercased() && !name.contains(where: \.isWhitespace), "header name \(name.debugDescription)")
                        check.require(!(name + value).unicodeScalars.contains { $0 == "\r" || $0 == "\n" || $0 == "\0" }, "CR, LF or NUL kept in \(name.debugDescription)")
                    }
                    if let encoding = request.headers["transfer-encoding"] {
                        check.require(encoding.lowercased() == "chunked" && request.headers["content-length"] == nil, "framed by \(encoding.debugDescription) and a length")
                    } else if let length = request.headers["content-length"] {
                        let digits = length.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
                        check.require(digits && Int(length) == request.body.count, "Content-Length \(length.debugDescription) for \(request.body.count) bytes")
                    }
                    // The request reads the same alone and with the next one behind it (pipelining).
                    check.require(HTTPParser.parse(Data(data.prefix(length)), maxBodySize: Self.maxBody) == outcome, "reads differently alone")
                    check.require(HTTPParser.parse(data + Data("GET / HTTP/1.1\r\n\r\n".utf8), maxBodySize: Self.maxBody) == outcome, "reads differently with more bytes")
                }
            }
        }

        // MARK: MCP

        static func mcpMessage(_ gen: inout FuzzGen) -> Data {
            if gen.chance(10) { return Data(gen.bytes(gen.int(0...64))) }
            var fields: [String] = []
            if gen.chance(90) { fields.append(#""jsonrpc":"2.0""#) }
            if gen.chance(85) {
                let id = gen.chance(50) ? gen.jsonScalar() : gen.json()
                fields.append(#""id":"# + id)
            }
            let method = gen.pick(["initialize", "ping", "tools/list", "tools/call", "tools/call", "notifications/initialized", "resources/list", "", "TOOLS/CALL"])
            if gen.chance(90) { fields.append(#""method":"# + (gen.chance(90) ? FuzzGen.quoted(method) : gen.json())) }
            if gen.chance(85) {
                var arguments: [String] = []
                for _ in 0..<gen.int(0...4) {
                    let value = gen.chance(70) ? gen.jsonScalar() : gen.json()
                    arguments.append(FuzzGen.quoted(gen.pick(["text", "id", "limit", "ref", "newTab", "url", "", "\u{202E}"])) + ":" + value)
                }
                let name = gen.chance(80) ? gen.pick(Self.toolNames) : gen.text(parts: 0...2)
                let protocolVersion = gen.chance(50) ? "2025-06-18" : gen.text(parts: 0...1)
                fields.append(#""params":{"name":"# + FuzzGen.quoted(name) + #","protocolVersion":"# + FuzzGen.quoted(protocolVersion)
                    + #","arguments":{"# + arguments.joined(separator: ",") + "}}")
            }
            var text = "{" + fields.joined(separator: ",") + "}"
            if gen.chance(25) { text = gen.mutate(text) }
            return Data(text.utf8)
        }

        @Test func mcpAnswersEveryRequestWithJSONRPC() {
            let corpus = [
                #"{"jsonrpc":"2.0","id":1e999,"method":"ping"}"#, #"{"jsonrpc":"2.0","id":-0,"method":"ping"}"#,
                #"{"jsonrpc":"2.0","id":9223372036854775808,"method":"ping"}"#, #"{"jsonrpc":"2.0","id":"\ud800","method":"ping"}"#,
                #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"tabs_open","arguments":{"text":1e999}}}"#,
                #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"agents_resume","arguments":{}}}"#,
                #"{"jsonrpc":"2.0","id":[[[[[]]]]],"method":"tools/list"}"#, "[]", "", "null", FuzzGen.nested(600, object: false),
                #"{"jsonrpc":"2.0","id":1,"method":"ping","#,
            ].map { Data($0.utf8) }
            let server = MCPServer()
            Fuzz.run("MCPServer.receive", corpus: corpus, generate: Self.mcpMessage) { data, check in
                let sent = try? JSONDecoder().decode(JSONValue.self, from: data)
                switch server.receive(data) {
                case .reply(let reply):
                    let answer = try? JSONDecoder().decode(JSONValue.self, from: reply)
                    check.require(answer?["jsonrpc"] == .string("2.0"), "the reply isn't JSON-RPC: \(String(decoding: reply.prefix(200), as: UTF8.self).debugDescription)")
                    check.require((answer?["result"] == nil) != (answer?["error"] == nil), "a reply needs exactly one of result and error")
                    // A message nested past MCPServer.maxNesting is refused before it is read, id included.
                    if let id = sent?["id"], id != .null, sent?["method"]?.stringValue != nil,
                       MCPServer.nestsAtMost(MCPServer.maxNesting, data) {
                        check.require(answer?["id"] == id, "id \(id) came back as \(String(describing: answer?["id"]))")
                    }
                case .run(let invocation, let id):
                    check.require(id != .null, "ran a notification")
                    check.require(server.catalog.descriptor(invocation.id)?.availableToAgents == true, "ran \(invocation.id), which agents may not run")
                case .cancel:
                    check.require(sent?["method"] == .string("notifications/cancelled"), "only notifications/cancelled cancels")
                case .none:
                    let isRequest = sent?["method"]?.stringValue != nil && sent?["id"] != nil && sent?["id"] != .null
                    check.require(!isRequest, "dropped a request")
                }
            }
        }

        @Test func toolResultsAreAlwaysJSON() {
            let server = MCPServer()
            Fuzz.run("MCPServer.response", generate: { gen in gen.text() }, check: { text, check in
                let data = server.response(to: .string(text), result: .success(CommandResult(text)))
                let failed = server.response(to: .number(-0.0), result: .failure(CommandError.invalidValue(text, text)))
                for reply in [data, failed] {
                    let answer = try? JSONDecoder().decode(JSONValue.self, from: reply)
                    check.require(answer?["result"]?["content"] != nil, "not a tool result")
                }
            })
        }

        // MARK: Remote access

        @Test func remoteAccessTakesOnlyItsOwnSecret() {
            var on = RemoteAccess()
            let secret = on.start().token
            let access = on
            let allowed = ["/\(secret)", "/\(secret)/", "/\(secret)/mcp", "/\(secret)/mcp/"]
            let corpus = allowed + [
                "/\(secret)/mcp/x", "//\(secret)", "/\(secret.uppercased())", "/\(secret)%2F", "/\(secret)\0", "/\(secret.dropLast())",
                "/\(secret)a", "/../\(secret)", "\(secret)", "/\(secret)/MCP", "/\u{FEFF}\(secret)", "",
            ]
            Fuzz.run("RemoteAccess.accepts", corpus: corpus, generate: { gen -> String in
                let path = gen.pick(allowed)
                return gen.chance(70) ? gen.mutate(path) : "/" + gen.text(parts: 0...3)
            }, check: { path, check in
                check.require(access.accepts(path: path) == allowed.contains(path), "accepted: \(access.accepts(path: path))")
            })
        }

        @Test func onlyChatGPTOriginsAndTunnelHostsPass() {
            let corpus = [
                "https://chatgpt.com", "https://chatgpt.com.attacker.example", "https://chatgpt.com@attacker.example",
                "https://attacker.example#.chatgpt.com", "https://attacker.example\\.chatgpt.com", "http://chatgpt.com", "null",
                "https://CHATGPT.COM", "https://xn--chatgpt-.com", "https://evilchatgpt.com", "https://a.openai.com:443",
            ]
            Fuzz.run("Origins and tunnel addresses", corpus: corpus, generate: { gen in
                gen.chance(50) ? gen.urlString() : "https://" + gen.host() + gen.pick(["", "/", ".chatgpt.com", ".trycloudflare.com", "@chatgpt.com"])
            }, check: { text, check in
                if RemoteMCP.allowsOrigin(text) {
                    let host = URL(string: text)?.host?.lowercased() ?? ""
                    // Bytes, not Characters: "/" and a tag character after it are one Character.
                    check.require(text.lowercased().utf8.starts(with: "https://".utf8), "allowed a page that isn't HTTPS")
                    check.require(!text.unicodeScalars.contains("@") && text.unicodeScalars.allSatisfy(\.isASCII), "allowed an origin with user info or odd characters")
                    check.require(["chatgpt.com", "openai.com"].contains { host == $0 || host.hasSuffix("." + $0) }, "allowed \(host)")
                }
                let outputs = [RemoteAccess.tunnelURL(inOutput: "| " + text + " |"),
                               RemoteAccess.tunnelURL(fromMetricsResponse: Data("HTTP/1.1 200 OK\r\n\r\n{\"hostname\":\(FuzzGen.quoted(text))}".utf8))]
                for case let url? in outputs {
                    let host = url.host ?? ""
                    let name = host.dropLast(".trycloudflare.com".count)
                    check.require(url.absoluteString == "https://" + host, "tunnel address \(url.absoluteString)")
                    check.require(host.hasSuffix(".trycloudflare.com") && !name.isEmpty && name != "api", "tunnel host \(host)")
                    check.require(name.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }, "tunnel name \(name)")
                }
            })
        }

        // MARK: Command arguments

        static func commandValue(_ gen: inout FuzzGen) -> CommandValue {
            switch gen.below(4) {
            case 0: return .integer(gen.pick([0, -1, 1, 30, 200, 201, Int.max, Int.min]))
            case 1: return .boolean(gen.chance(50))
            default: return .string(gen.text(parts: 0...3))
            }
        }

        @Test func agentArgumentsNeverBreakTheirChecks() {
            let catalog = CommandCatalog()
            let ids = catalog.descriptors.map(\.id)
            let pageIDs: [CommandID] = [.pageFind, .pageClick, .pageType, .pageScroll, .pagePress]
            let names = ["limit", "ref", "selector", "text", "field", "direction", "amount", "key", "trusted", "clear", "submit", "id", "url", ""]
            Fuzz.run("Command arguments", generate: { gen -> CommandInvocation in
                var arguments: [String: CommandValue] = [:]
                for _ in 0..<gen.int(0...4) {
                    let name = gen.pick(names)
                    arguments[name] = Self.commandValue(&gen)
                }
                let id = gen.chance(70) ? gen.pick(pageIDs) : gen.pick(ids)
                return CommandInvocation(id, arguments)
            }, check: { invocation, check in
                if let descriptor = try? catalog.validate(invocation) {
                    for argument in descriptor.arguments {
                        if let value = invocation.arguments[argument.name] { check.require(value.kind == argument.kind, "\(argument.name) has the wrong kind") }
                    }
                }
                guard let action = try? PageAction(invocation) else { return }
                if case .find(_, _, let limit) = action { check.require((1...PageAction.maxFindLimit).contains(limit), "find limit \(limit)") }
                if case .scroll(_, let amount?, _) = action { check.require(amount > 0, "scroll amount \(amount)") }
                check.require(!action.input.isEmpty, "no script input")
            })
        }

        @Test func commandLineAndShortcutArgumentsParse() {
            let ids = CommandCatalog().descriptors.map(\.id.rawValue)
            Fuzz.run("CommandLineInput and argumentsJSON", generate: { gen -> [String] in
                var args = [gen.chance(80) ? gen.pick(ids) : gen.text(parts: 0...2)]
                for _ in 0..<gen.int(0...4) {
                    let value = gen.chance(50) ? gen.pick(["true", "false", "1", "-0", "9223372036854775808", "", "=", "yes"]) : gen.text(parts: 0...2)
                    args.append(gen.chance(70) ? gen.pick(["text", "newTab", "id", "limit", ""]) + "=" + value : value)
                }
                args.append(gen.chance(50) ? gen.json() : "{" + FuzzGen.quoted(gen.word()) + ":" + gen.jsonScalar() + "}")
                return args
            }, check: { args, check in
                if let invocation = try? CommandLineInput.invocation(Array(args.dropLast())) {
                    check.require(invocation.id.rawValue == args[0], "ran \(invocation.id) for \(args[0])")
                }
                if let invocation = try? CommandInvocation(.tabsNew, argumentsJSON: args.last) {
                    check.require(invocation.id == .tabsNew, "changed the command")
                    let encoded = try? JSONEncoder().encode(invocation.arguments)
                    check.require(encoded != nil, "arguments that can't be written back")
                }
            })
        }
    }
}
