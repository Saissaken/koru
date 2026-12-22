import Foundation

// ChatGPT reaches MCP servers only on the internet, over HTTPS. Koru stays on the Mac: while the
// user has it on, a small HTTP server on 127.0.0.1 takes MCP requests whose path carries a secret,
// and a tunnel the user runs (Cloudflare's quick tunnel, no account) gives it a public address.

// MARK: - HTTP/1.1

/// One HTTP request, as the local server reads it. Header names are lowercased.
public struct HTTPRequest: Equatable, Sendable {
    public var method: String
    public var target: String
    public var version: String
    public var headers: [String: String]
    public var body: Data

    public init(method: String, target: String, version: String = "HTTP/1.1", headers: [String: String] = [:], body: Data = Data()) {
        self.method = method
        self.target = target
        self.version = version
        self.headers = headers
        self.body = body
    }

    /// The target without its query.
    public var path: String {
        target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? target
    }

    /// Whether the client wants the connection closed after the answer.
    public var closesConnection: Bool {
        let connection = headers["connection"]?.lowercased() ?? ""
        if version == "HTTP/1.0" { return !connection.contains("keep-alive") }
        return connection.contains("close")
    }
}

public struct HTTPResponse: Equatable, Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = headers
        self.body = body
    }

    public static func text(_ status: Int, _ text: String) -> HTTPResponse {
        HTTPResponse(status: status, headers: ["Content-Type": "text/plain; charset=utf-8"], body: Data(text.utf8))
    }

    public static func json(_ data: Data) -> HTTPResponse {
        HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: data)
    }

    public var reason: String {
        switch status {
        case 200: "OK"
        case 202: "Accepted"
        case 400: "Bad Request"
        case 403: "Forbidden"
        case 404: "Not Found"
        case 405: "Method Not Allowed"
        case 413: "Content Too Large"
        case 431: "Request Header Fields Too Large"
        case 501: "Not Implemented"
        default: "Status"
        }
    }

    /// The bytes to send. Always with a length, so the connection can stay open.
    public func serialized(closing: Bool = false) -> Data {
        var all = headers
        all["Content-Length"] = String(body.count)
        all["Cache-Control"] = "no-store"
        if closing { all["Connection"] = "close" }
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        for (name, value) in all.sorted(by: { $0.key < $1.key }) { head += "\(name): \(value)\r\n" }
        head += "\r\n"
        return Data(head.utf8) + body
    }
}

/// Reads HTTP/1.1 requests from the bytes received so far. Pure, so it's tested on Linux.
public enum HTTPParser {
    public static let maxHeaderSize = 16 * 1024

    public enum Outcome: Equatable, Sendable {
        /// Wait for more bytes.
        case incomplete
        /// A whole request, and how many bytes it took.
        case request(HTTPRequest, length: Int)
        /// Answer this, then close the connection.
        case invalid(HTTPResponse)
    }

    public static func parse(_ data: Data, maxBodySize: Int) -> Outcome {
        guard let headEnd = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > maxHeaderSize ? .invalid(HTTPResponse(status: 431)) : .incomplete
        }
        guard headEnd.lowerBound - data.startIndex <= maxHeaderSize else { return .invalid(HTTPResponse(status: 431)) }
        let headBytes = data[data.startIndex..<headEnd.lowerBound]
        // A lone CR or LF ends a line for some HTTP readers and not for others, which is how a
        // request gets read two ways; NUL has no place in a head either.
        guard !hasBareLineBreakOrNUL(headBytes), let head = String(data: headBytes, encoding: .utf8) else {
            return .invalid(HTTPResponse(status: 400))
        }
        var lines = head.components(separatedBy: "\r\n")
        // A bare CR or LF, or a NUL, is read differently by other parsers (request smuggling): refuse it.
        guard !lines.contains(where: { $0.unicodeScalars.contains { $0 == "\r" || $0 == "\n" || $0 == "\0" } }) else {
            return .invalid(HTTPResponse(status: 400))
        }
        let requestLine = lines.removeFirst().split(separator: " ", omittingEmptySubsequences: false)
        guard requestLine.count == 3, !requestLine[0].isEmpty, requestLine[1].hasPrefix("/"), requestLine[2].hasPrefix("HTTP/1.") else {
            return .invalid(HTTPResponse(status: 400))
        }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { return .invalid(HTTPResponse(status: 400)) }
            let name = line[..<colon].lowercased()
            guard !name.isEmpty, name.unicodeScalars.allSatisfy(isTokenCharacter) else { return .invalid(HTTPResponse(status: 400)) }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = headers[name].map { $0 + ", " + value } ?? value
        }

        let bodyStart = headEnd.upperBound
        let body: Data
        let end: Int
        if let encoding = headers["transfer-encoding"]?.lowercased() {
            // Both headers at once is how requests get smuggled; refuse it.
            guard headers["content-length"] == nil else { return .invalid(HTTPResponse(status: 400)) }
            guard encoding == "chunked" else { return .invalid(HTTPResponse(status: 501)) }
            switch decodeChunked(data, from: bodyStart, maxBodySize: maxBodySize) {
            case .incomplete: return .incomplete
            case .invalid(let response): return .invalid(response)
            case .done(let decoded, let next):
                body = decoded
                end = next
            }
        } else if let raw = headers["content-length"] {
            guard !raw.isEmpty, raw.utf8.count <= 12, raw.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }), let length = Int(raw) else {
                return .invalid(HTTPResponse(status: 400))
            }
            guard length <= maxBodySize else { return .invalid(HTTPResponse(status: 413)) }
            guard data.endIndex - bodyStart >= length else { return .incomplete }
            body = Data(data[bodyStart..<bodyStart + length])
            end = bodyStart + length
        } else {
            body = Data()
            end = bodyStart
        }
        let request = HTTPRequest(
            method: String(requestLine[0]), target: String(requestLine[1]), version: String(requestLine[2]),
            headers: headers, body: body
        )
        return .request(request, length: end - data.startIndex)
    }

    /// Most chunks one body may have. Each read of the connection decodes the body again from its
    /// start, so a body of one-byte chunks would otherwise cost time growing with its square.
    public static let maxChunks = 1024

    /// Whether a CR comes without its LF, an LF without its CR, or a NUL.
    static func hasBareLineBreakOrNUL(_ bytes: Data) -> Bool {
        var previous: UInt8 = 0
        for byte in bytes {
            if byte == 0 { return true }
            if byte == UInt8(ascii: "\n"), previous != UInt8(ascii: "\r") { return true }
            if previous == UInt8(ascii: "\r"), byte != UInt8(ascii: "\n") { return true }
            previous = byte
        }
        return previous == UInt8(ascii: "\r")
    }

    /// A character allowed in a header name (RFC 9110's `tchar`).
    static func isTokenCharacter(_ scalar: Unicode.Scalar) -> Bool {
        guard scalar.isASCII else { return false }
        let value = scalar.value
        let isAlphanumeric = (48...57).contains(value) || (65...90).contains(value) || (97...122).contains(value)
        return isAlphanumeric || "!#$%&'*+-.^_`|~".unicodeScalars.contains(scalar)
    }

    private enum Chunked {
        case incomplete
        case invalid(HTTPResponse)
        case done(Data, next: Int)
    }

    private static func decodeChunked(_ data: Data, from start: Int, maxBodySize: Int) -> Chunked {
        let crlf = Data("\r\n".utf8)
        var body = Data()
        var i = start
        var chunks = 0
        while true {
            chunks += 1
            guard chunks <= maxChunks + 1 else { return .invalid(HTTPResponse(status: 413)) }
            guard let lineEnd = data.range(of: crlf, in: i..<data.endIndex) else {
                return data.endIndex - i > 1024 ? .invalid(HTTPResponse(status: 400)) : .incomplete
            }
            let line = String(decoding: data[i..<lineEnd.lowerBound], as: UTF8.self)
            let sizeText = (line.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
                .trimmingCharacters(in: .whitespaces)
            guard !sizeText.isEmpty, sizeText.count <= 8, sizeText.allSatisfy(\.isHexDigit), let size = Int(sizeText, radix: 16) else {
                return .invalid(HTTPResponse(status: 400))
            }
            i = lineEnd.upperBound
            if size == 0 {
                // Optional trailers, then an empty line.
                while true {
                    guard let trailerEnd = data.range(of: crlf, in: i..<data.endIndex) else {
                        return data.endIndex - i > maxHeaderSize ? .invalid(HTTPResponse(status: 431)) : .incomplete
                    }
                    let isEmpty = trailerEnd.lowerBound == i
                    i = trailerEnd.upperBound
                    if isEmpty { return .done(body, next: i) }
                }
            }
            guard body.count + size <= maxBodySize else { return .invalid(HTTPResponse(status: 413)) }
            guard data.endIndex - i >= size + 2 else { return .incomplete }
            body.append(data[i..<i + size])
            guard data[i + size] == UInt8(ascii: "\r"), data[i + size + 1] == UInt8(ascii: "\n") else {
                return .invalid(HTTPResponse(status: 400))
            }
            i += size + 2
        }
    }
}

// MARK: - Remote access

/// Whether ChatGPT may reach Koru from the internet right now. Off by default, kept only in
/// memory (so quitting turns it off), and it turns off by itself after a while.
public struct RemoteAccess: Equatable, Sendable {
    /// The local HTTP server. Listens on 127.0.0.1 only; the tunnel forwards to it.
    public static let port: UInt16 = 47822
    /// Where `cloudflared` reports the quick tunnel's address, so Koru can read it.
    public static let tunnelMetricsPort: UInt16 = 47823
    public static let clientName = "ChatGPT"
    public static let maxRequestSize = 4 * 1024 * 1024
    /// Turning it on again before then keeps the same address for another period.
    public static let duration: TimeInterval = 60 * 60

    /// Starts a Cloudflare quick tunnel to the local server. No account needed; the address changes each time.
    public static let tunnelCommand =
        "cloudflared tunnel --no-autoupdate --metrics 127.0.0.1:\(tunnelMetricsPort) --url http://127.0.0.1:\(port)"

    /// Holds the secret that goes in the connector address.
    public private(set) var client: AgentClient?
    /// The tunnel's public address, like `https://some-words.trycloudflare.com`.
    public private(set) var publicURL: URL?
    public private(set) var expiresAt: Date?

    public init() {}

    public var isOn: Bool { client != nil }

    public func isActive(now: Date = Date()) -> Bool {
        guard client != nil, let expiresAt else { return false }
        return now < expiresAt
    }

    /// Turns it on with a new secret, or keeps the current one and pushes the end back.
    @discardableResult
    public mutating func start(now: Date = Date()) -> AgentClient {
        let client: AgentClient
        if isActive(now: now), let current = self.client {
            client = current
        } else {
            client = AgentClient(name: Self.clientName)
            publicURL = nil
        }
        self.client = client
        expiresAt = now.addingTimeInterval(Self.duration)
        return client
    }

    /// Forgets the secret: the old address stops working at once.
    public mutating func stop() {
        client = nil
        publicURL = nil
        expiresAt = nil
    }

    public mutating func setPublicURL(_ url: URL?) {
        guard isOn else { return }
        publicURL = url
    }

    /// The address to paste in ChatGPT: the tunnel's address and the secret.
    public var connectorURL: URL? {
        guard let client, let publicURL, var components = URLComponents(url: publicURL, resolvingAgainstBaseURL: false) else { return nil }
        components.path = "/\(client.token)/mcp"
        return components.url
    }

    /// Accepts `/<secret>`, `/<secret>/` and `/<secret>/mcp`. Everything else is a 404.
    public func accepts(path: String) -> Bool {
        guard let secret = client?.token, path.hasPrefix("/") else { return false }
        let rest = path.dropFirst()
        let segment = rest.prefix { $0 != "/" }
        let tail = rest.dropFirst(segment.count)
        guard tail.isEmpty || tail == "/" || tail == "/mcp" || tail == "/mcp/" else { return false }
        return Self.constantTimeEquals(String(segment), secret)
    }

    /// Compares in constant time, so the secret can't be guessed byte by byte.
    static func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let given = Array(a.utf8), expected = Array(b.utf8)
        guard given.count == expected.count else { return false }
        return zip(given, expected).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    public var status: RemoteAccessStatus {
        RemoteAccessStatus(isOn: isOn, connectorURL: connectorURL, expiresAt: expiresAt, tunnelCommand: Self.tunnelCommand)
    }

    // MARK: Tunnel address

    /// The quick tunnel's address from `cloudflared`'s own output, which prints it in a box.
    public static func tunnelURL(inOutput text: String) -> URL? {
        for word in text.split(whereSeparator: { $0.isWhitespace || $0 == "|" }) where word.hasPrefix("https://") {
            if let host = URLComponents(string: String(word))?.host?.lowercased(), isQuickTunnelHost(host) {
                return URL(string: "https://\(host)")
            }
        }
        return nil
    }

    /// The quick tunnel's address from `cloudflared`'s metrics server: `GET /quicktunnel`
    /// answers `{"hostname":"…"}`, empty until the tunnel is up. Takes the whole HTTP response.
    public static func tunnelURL(fromMetricsResponse data: Data) -> URL? {
        guard let open = data.firstIndex(of: UInt8(ascii: "{")), let close = data.lastIndex(of: UInt8(ascii: "}")), open < close,
              let json = try? JSONDecoder().decode(JSONValue.self, from: Data(data[open...close])),
              let host = json["hostname"]?.stringValue?.lowercased(), isQuickTunnelHost(host) else { return nil }
        return URL(string: "https://\(host)")
    }

    static func isQuickTunnelHost(_ host: String) -> Bool {
        let name = host.dropLast(".trycloudflare.com".count)
        return host.hasSuffix(".trycloudflare.com") && !name.isEmpty && name != "api"
            && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }
}

/// What `agents.remoteStatus` answers.
public struct RemoteAccessStatus: Codable, Equatable, Sendable {
    public var isOn: Bool
    public var connectorURL: URL?
    public var expiresAt: Date?
    public var tunnelCommand: String
}

// MARK: - MCP over HTTP

/// MCP's Streamable HTTP transport, the part ChatGPT uses: each POST carries one JSON-RPC
/// message and gets a JSON answer. Koru sends no server-initiated messages, so there's no
/// event stream (GET is 405) and no session.
public enum RemoteMCP {
    public enum Action: Equatable, Sendable {
        case respond(HTTPResponse)
        /// Run the command as the ChatGPT agent, then answer with `MCPServer.response(to:result:)` as JSON.
        case run(CommandInvocation, requestID: JSONValue)
    }

    public static func handle(_ request: HTTPRequest, access: RemoteAccess, mcp: MCPServer, now: Date = Date()) -> Action {
        // Off, expired or a wrong secret all look the same: nothing here.
        guard access.isActive(now: now), access.accepts(path: request.path) else { return .respond(.text(404, "Not found.")) }
        // A web page in a browser can't use it either (DNS rebinding); ChatGPT's servers send no Origin.
        if let origin = request.headers["origin"], !allowsOrigin(origin) { return .respond(.text(403, "Forbidden.")) }
        guard request.method == "POST" else { return .respond(HTTPResponse(status: 405, headers: ["Allow": "POST"])) }
        switch mcp.receive(request.body) {
        case .reply(let data): return .respond(.json(data))
        case .run(let invocation, let id): return .run(invocation, requestID: id)
        // Each POST runs to its end: a cancel has nothing to stop here.
        case .none, .cancel: return .respond(HTTPResponse(status: 202))
        }
    }

    /// An Origin header is exactly `https://host[:port]`, so anything else is refused before it
    /// reaches a URL parser: user info, a path, odd or non-ASCII characters (Foundation on Linux
    /// and on the Mac read those differently).
    static func allowsOrigin(_ origin: String) -> Bool {
        let scheme = "https://"
        guard origin.utf8.starts(with: scheme.utf8) else { return false }
        let rest = origin.utf8.dropFirst(scheme.utf8.count)
        let hostAndPort = rest.split(separator: UInt8(ascii: ":"), maxSplits: 1, omittingEmptySubsequences: false)
        guard let hostBytes = hostAndPort.first, !hostBytes.isEmpty,
              hostBytes.allSatisfy({ isHostByte($0) }) else { return false }
        if hostAndPort.count == 2 {
            let port = hostAndPort[1]
            guard (1...5).contains(port.count), port.allSatisfy({ (0x30...0x39).contains($0) }) else { return false }
        }
        let host = String(decoding: hostBytes, as: UTF8.self).lowercased()
        return ["chatgpt.com", "openai.com"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func isHostByte(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, UInt8(ascii: "-"), UInt8(ascii: "."): true
        default: false
        }
    }
}
