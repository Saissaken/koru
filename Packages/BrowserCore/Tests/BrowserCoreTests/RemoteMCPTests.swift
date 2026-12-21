import Foundation
import Testing
@testable import BrowserCore

@Suite struct HTTPParserTests {
    let max = 1024

    @Test func readsARequestWithContentLength() {
        let raw = Data("POST /abc/mcp?x=1 HTTP/1.1\r\nHost: example\r\nContent-Type: application/json\r\nContent-Length: 4\r\n\r\n{}{}GET".utf8)
        guard case .request(let request, let length) = HTTPParser.parse(raw, maxBodySize: max) else {
            Issue.record("Expected a request")
            return
        }
        #expect(request.method == "POST")
        #expect(request.path == "/abc/mcp")
        #expect(request.headers["content-type"] == "application/json")
        #expect(request.body == Data("{}{}".utf8))
        #expect(length == raw.count - 3)
        #expect(!request.closesConnection)
    }

    @Test func waitsForTheWholeRequest() {
        #expect(HTTPParser.parse(Data("POST / HTTP/1.1\r\nContent-Le".utf8), maxBodySize: max) == .incomplete)
        #expect(HTTPParser.parse(Data("POST / HTTP/1.1\r\nContent-Length: 10\r\n\r\n12345".utf8), maxBodySize: max) == .incomplete)
    }

    @Test func decodesChunkedBodies() {
        let raw = Data("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2;ext=1\r\nde\r\n0\r\n\r\n".utf8)
        guard case .request(let request, let length) = HTTPParser.parse(raw, maxBodySize: max) else {
            Issue.record("Expected a request")
            return
        }
        #expect(request.body == Data("abcde".utf8))
        #expect(length == raw.count)
        #expect(HTTPParser.parse(raw.dropLast(4), maxBodySize: max) == .incomplete)
    }

    @Test func refusesBadOrLargeRequests() {
        func status(_ text: String) -> Int? {
            if case .invalid(let response) = HTTPParser.parse(Data(text.utf8), maxBodySize: max) { return response.status }
            return nil
        }
        #expect(status("POST / HTTP/1.1\r\nContent-Length: 5000\r\n\r\n") == 413)
        #expect(status("POST / HTTP/1.1\r\nContent-Length: -1\r\n\r\n") == 400)
        #expect(status("POST / HTTP/1.1\r\nContent-Length: 1\r\nTransfer-Encoding: chunked\r\n\r\n") == 400)
        #expect(status("POST / HTTP/1.1\r\nTransfer-Encoding: gzip\r\n\r\n") == 501)
        #expect(status("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n") == 400)
        #expect(status("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n800\r\n") == 413)
        #expect(status("garbage\r\n\r\n") == 400)
        #expect(status("GET / HTTP/1.1\r\nNoColon\r\n\r\n") == 400)
        #expect(status(String(repeating: "a", count: HTTPParser.maxHeaderSize + 1)) == 431)
    }

    @Test func writesResponsesWithALength() {
        let text = String(decoding: HTTPResponse.json(Data("{}".utf8)).serialized(closing: true), as: UTF8.self)
        #expect(text.hasPrefix("HTTP/1.1 200 OK\r\n"))
        #expect(text.contains("Content-Length: 2\r\n"))
        #expect(text.contains("Content-Type: application/json\r\n"))
        #expect(text.contains("Connection: close\r\n"))
        #expect(text.hasSuffix("\r\n\r\n{}"))
    }

    @Test func http10ClosesUnlessKeptAlive() {
        #expect(HTTPRequest(method: "GET", target: "/", version: "HTTP/1.0").closesConnection)
        #expect(!HTTPRequest(method: "GET", target: "/", version: "HTTP/1.0", headers: ["connection": "keep-alive"]).closesConnection)
        #expect(HTTPRequest(method: "GET", target: "/", headers: ["connection": "close"]).closesConnection)
    }
}

@Suite struct RemoteAccessTests {
    let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func offByDefaultAndTurnsOffByItself() {
        var access = RemoteAccess()
        #expect(!access.isOn && !access.isActive(now: now))
        let client = access.start(now: now)
        #expect(client.name == "ChatGPT" && client.token.count == 43)
        #expect(access.isActive(now: now.addingTimeInterval(RemoteAccess.duration - 1)))
        #expect(!access.isActive(now: now.addingTimeInterval(RemoteAccess.duration)))
        access.stop()
        #expect(!access.isOn && access.connectorURL == nil)
    }

    @Test func startingAgainKeepsTheAddressUntilItExpires() {
        var access = RemoteAccess()
        let first = access.start(now: now)
        access.setPublicURL(URL(string: "https://a-b.trycloudflare.com"))
        #expect(access.start(now: now.addingTimeInterval(60)).token == first.token)
        #expect(access.publicURL != nil)
        #expect(access.expiresAt == now.addingTimeInterval(60 + RemoteAccess.duration))
        let later = access.start(now: now.addingTimeInterval(60 + RemoteAccess.duration))
        #expect(later.token != first.token && access.publicURL == nil)
    }

    @Test func connectorURLCarriesTheSecret() {
        var access = RemoteAccess()
        access.setPublicURL(URL(string: "https://ignored.trycloudflare.com"))
        #expect(access.publicURL == nil)
        let client = access.start(now: now)
        #expect(access.connectorURL == nil)
        access.setPublicURL(URL(string: "https://a-b.trycloudflare.com"))
        #expect(access.connectorURL?.absoluteString == "https://a-b.trycloudflare.com/\(client.token)/mcp")
        #expect(access.status.connectorURL == access.connectorURL && access.status.isOn)
    }

    @Test func onlyTheSecretPathIsAccepted() {
        var access = RemoteAccess()
        #expect(!access.accepts(path: "/"))
        let secret = access.start(now: now).token
        #expect(access.accepts(path: "/\(secret)"))
        #expect(access.accepts(path: "/\(secret)/"))
        #expect(access.accepts(path: "/\(secret)/mcp"))
        #expect(!access.accepts(path: "/\(secret)/sse"))
        let wrong = String(secret.dropLast()) + (secret.hasSuffix("x") ? "y" : "x")
        #expect(!access.accepts(path: "/\(wrong)/mcp"))
        #expect(!access.accepts(path: "/mcp"))
        #expect(!access.accepts(path: "/"))
        #expect(!access.accepts(path: "\(secret)"))
    }

    @Test func readsTheTunnelAddressFromCloudflaredOutput() {
        let output = """
        2026-12-16T10:00:00Z INF Requesting new quick Tunnel on trycloudflare.com...
        2026-12-16T10:00:01Z INF +--------------------------------------------------------------------------------------------+
        2026-12-16T10:00:01Z INF |  Your quick Tunnel has been created! Visit it at (it may take some time to be reachable):  |
        2026-12-16T10:00:01Z INF |  https://seasonal-words-here-now.trycloudflare.com                                         |
        """
        #expect(RemoteAccess.tunnelURL(inOutput: output)?.absoluteString == "https://seasonal-words-here-now.trycloudflare.com")
        #expect(RemoteAccess.tunnelURL(inOutput: "see https://api.trycloudflare.com and https://evil.example.com") == nil)
    }

    @Test func readsTheTunnelAddressFromMetrics() {
        let response = Data("HTTP/1.1 200 OK\r\nContent-Length: 46\r\n\r\n{\"hostname\":\"Some-Words.trycloudflare.com\"}".utf8)
        #expect(RemoteAccess.tunnelURL(fromMetricsResponse: response)?.absoluteString == "https://some-words.trycloudflare.com")
        #expect(RemoteAccess.tunnelURL(fromMetricsResponse: Data("{\"hostname\":\"\"}".utf8)) == nil)
        #expect(RemoteAccess.tunnelURL(fromMetricsResponse: Data("{\"hostname\":\"evil.com/x.trycloudflare.com\"}".utf8)) == nil)
        #expect(RemoteAccess.tunnelURL(fromMetricsResponse: Data("HTTP/1.1 404".utf8)) == nil)
    }

    @Test func tunnelCommandPointsAtTheLocalServer() {
        #expect(RemoteAccess.tunnelCommand.contains("--url http://127.0.0.1:\(RemoteAccess.port)"))
        #expect(RemoteAccess.tunnelCommand.contains("--metrics 127.0.0.1:\(RemoteAccess.tunnelMetricsPort)"))
    }
}

@Suite struct RemoteMCPTests {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let mcp = MCPServer()

    func post(_ path: String, _ body: String, headers: [String: String] = [:]) -> HTTPRequest {
        HTTPRequest(method: "POST", target: path, headers: headers, body: Data(body.utf8))
    }

    func status(_ action: RemoteMCP.Action) -> Int? {
        if case .respond(let response) = action { return response.status }
        return nil
    }

    @Test func notFoundWhenOffOrWrongSecret() {
        var access = RemoteAccess()
        let ping = #"{"jsonrpc":"2.0","id":1,"method":"ping"}"#
        #expect(status(RemoteMCP.handle(post("/x/mcp", ping), access: access, mcp: mcp, now: now)) == 404)
        let secret = access.start(now: now).token
        #expect(status(RemoteMCP.handle(post("/wrong/mcp", ping), access: access, mcp: mcp, now: now)) == 404)
        #expect(status(RemoteMCP.handle(post("/\(secret)/mcp", ping), access: access, mcp: mcp, now: now)) == 200)
        let expired = now.addingTimeInterval(RemoteAccess.duration + 1)
        #expect(status(RemoteMCP.handle(post("/\(secret)/mcp", ping), access: access, mcp: mcp, now: expired)) == 404)
    }

    @Test func speaksStreamableHTTP() throws {
        var access = RemoteAccess()
        let path = "/\(access.start(now: now).token)/mcp"
        let initialize = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#
        guard case .respond(let response) = RemoteMCP.handle(post(path, initialize), access: access, mcp: mcp, now: now) else {
            Issue.record("Expected a response")
            return
        }
        #expect(response.headers["Content-Type"] == "application/json")
        let json = try JSONDecoder().decode(JSONValue.self, from: response.body)
        #expect(json["result"]?["protocolVersion"]?.stringValue == "2025-06-18")

        let notification = #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#
        #expect(status(RemoteMCP.handle(post(path, notification), access: access, mcp: mcp, now: now)) == 202)
        let get = HTTPRequest(method: "GET", target: path)
        #expect(status(RemoteMCP.handle(get, access: access, mcp: mcp, now: now)) == 405)

        let call = #"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"tabs_list"}}"#
        #expect(RemoteMCP.handle(post(path, call), access: access, mcp: mcp, now: now) == .run(CommandInvocation(.tabsList), requestID: .number(7)))
    }

    @Test func refusesWebPages() {
        var access = RemoteAccess()
        let path = "/\(access.start(now: now).token)"
        let ping = #"{"jsonrpc":"2.0","id":1,"method":"ping"}"#
        #expect(status(RemoteMCP.handle(post(path, ping, headers: ["origin": "https://evil.example"]), access: access, mcp: mcp, now: now)) == 403)
        #expect(status(RemoteMCP.handle(post(path, ping, headers: ["origin": "https://chatgpt.com"]), access: access, mcp: mcp, now: now)) == 200)
    }

    /// FUZZ-13: an Origin with user info and a tag character passed. Its host was chatgpt.com, so it
    /// opened nothing, but an Origin is only ever `https://host[:port]`.
    @Test func originsAreOnlySchemeHostAndPort() {
        for origin in ["https://chatgpt.com", "https://CHATGPT.COM", "https://a.openai.com:443", "https://chat.openai.com"] {
            #expect(RemoteMCP.allowsOrigin(origin), "\(origin)")
        }
        for origin in [
            "https://\u{E002E}AYRYJ9~@chatgpt.com", "https://x@chatgpt.com", "https://chatgpt.com/", "https://chatgpt.com:",
            "https://chatgpt.com:443x", "https://chatgpt.com\u{E002E}", "https://chatgpt.com?x", "https://chatgpt.com#x",
            "HTTPS://chatgpt.com", "https://chatgpt.com.evil.example", "https://evilchatgpt.com", "https://", "null",
        ] {
            #expect(!RemoteMCP.allowsOrigin(origin), "\(origin.debugDescription)")
        }
    }
}

@Suite struct ChatGPTClientKindTests {
    @Test func chatGPTHasNoConfigFile() {
        let kind = AgentClientKind(rawValue: "chatgpt")
        #expect(kind == .chatGPT && kind?.displayName == "ChatGPT")
        #expect(kind?.configFile == nil && kind?.configFolder == nil)
        #expect(throws: (any Error).self) { try AgentClientKind.chatGPT.updatedConfig(nil, helper: "/koru", token: "t") }
    }
}
