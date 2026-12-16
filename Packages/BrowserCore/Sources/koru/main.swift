// koru: the command line for Koru, and the bridge agents use to reach it over MCP.
//
//   koru list                         every command
//   koru tabs.open example.com        run a command
//   koru pair                         ask Koru for a token (once per Mac)
//   koru mcp                          MCP over stdin/stdout, for Claude, Codex and other agents
//
// It talks to the running app on 127.0.0.1. Built for Linux too, so its logic is tested in CI.

import BrowserCore
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

let arguments = Array(CommandLine.arguments.dropFirst())

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

enum Paths {
    /// Where `koru pair` keeps the token, readable only by this user.
    static let tokenFile = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".config/koru/token")
}

func storedToken() -> String? {
    if let env = ProcessInfo.processInfo.environment["KORU_TOKEN"], !env.isEmpty { return env }
    return (try? String(contentsOf: Paths.tokenFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// A blocking, newline-delimited TCP connection to the app. In `koru mcp` one thread reads and
/// the other writes; they share only the socket, which is safe.
final class Bridge: @unchecked Sendable {
    let fd: Int32
    private var buffer = Data()

    init() {
        #if canImport(Darwin)
        fd = socket(AF_INET, SOCK_STREAM, 0)
        #else
        fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #endif
        guard fd >= 0 else { fail("koru: can't create a socket.") }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = AgentBridge.port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard result == 0 else {
            fail("koru: Koru isn't running, or no agent is connected yet. Open Koru and use Settings › Agents, or run `koru pair`.")
        }
    }

    func send(_ data: Data) {
        var line = data
        line.append(UInt8(ascii: "\n"))
        line.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let n = write(fd, raw.baseAddress! + offset, raw.count - offset)
                if n <= 0 { fail("koru: lost the connection to Koru.") }
                offset += n
            }
        }
    }

    /// The next line, or nil when Koru closes the connection.
    func readLine() -> Data? {
        var chunk = [UInt8](repeating: 0, count: 65536)
        while true {
            if let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                let line = Data(buffer[buffer.startIndex..<newline])
                buffer = Data(buffer[buffer.index(after: newline)...])
                return line
            }
            let n = read(fd, &chunk, chunk.count)
            if n <= 0 { return nil }
            buffer.append(contentsOf: chunk[0..<n])
        }
    }

    func hello(_ hello: AgentBridge.Hello) -> AgentBridge.Reply {
        send(encoded(hello))
        guard let line = readLine(), let reply = try? JSONDecoder().decode(AgentBridge.Reply.self, from: line) else {
            fail("koru: Koru closed the connection.")
        }
        return reply
    }

    /// Our own message types always encode; a failure here is a bug, so say so plainly.
    private func encoded(_ value: some Encodable) -> Data {
        do { return try JSONEncoder().encode(value) } catch { fail("koru: can't encode a message: \(error)") }
    }

    /// Connects with the stored token.
    static func authenticated() -> Bridge {
        guard let token = storedToken() else {
            fail("koru: no token. Run `koru pair`, or connect your agent app from Koru: Settings › Agents.")
        }
        let bridge = Bridge()
        let reply = bridge.hello(AgentBridge.Hello(token: token))
        guard reply.ok else { fail("koru: \(reply.error ?? "Koru refused the connection.")") }
        return bridge
    }

    /// One JSON-RPC request and its response.
    func request(_ method: String, _ params: JSONValue, id: Int = 1) -> JSONValue {
        let message = JSONValue.object(["jsonrpc": .string("2.0"), "id": .number(Double(id)), "method": .string(method), "params": params])
        send(encoded(message))
        while let line = readLine() {
            if let value = try? JSONDecoder().decode(JSONValue.self, from: line), value["id"] == .number(Double(id)) { return value }
        }
        fail("koru: Koru closed the connection.")
    }
}

/// Copies stdin to Koru and Koru to stdout, line by line, until either side closes.
func bridgeMCP() -> Never {
    let bridge = Bridge.authenticated()
    let reader = Thread {
        while let line = bridge.readLine() {
            var out = line
            out.append(UInt8(ascii: "\n"))
            FileHandle.standardOutput.write(out)
        }
        exit(0)
    }
    reader.start()
    while let line = Swift.readLine(strippingNewline: true) {
        if !line.isEmpty { bridge.send(Data(line.utf8)) }
    }
    exit(0)
}

func pair() -> Never {
    let bridge = Bridge()
    print("Waiting for you to click Allow in Koru…")
    let reply = bridge.hello(AgentBridge.Hello(pair: "Terminal"))
    guard reply.ok, let token = reply.token else { fail("koru: \(reply.error ?? "Not allowed.")") }
    do {
        try FileManager.default.createDirectory(at: Paths.tokenFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: Paths.tokenFile.path, contents: Data(token.utf8), attributes: [.posixPermissions: 0o600])
    }
    catch { fail("koru: can't save the token: \(error)") }
    print("Paired. Try: koru tabs.list")
    exit(0)
}

func list() -> Never {
    let response = Bridge.authenticated().request("tools/list", .object([:]))
    guard case .array(let tools)? = response["result"]?["tools"] else { fail("koru: unexpected answer from Koru.") }
    for tool in tools {
        let name = (tool["name"]?.stringValue ?? "").replacingOccurrences(of: "_", with: ".")
        var args: [String] = []
        if case .object(let properties)? = tool["inputSchema"]?["properties"] {
            var required: Set<String> = []
            if case .array(let names)? = tool["inputSchema"]?["required"] { required = Set(names.compactMap(\.stringValue)) }
            args = properties.keys.sorted().map { required.contains($0) ? "\($0)=…" : "[\($0)=…]" }
        }
        print(([name] + args).joined(separator: " ").padding(toLength: 44, withPad: " ", startingAt: 0), tool["description"]?.stringValue ?? "")
    }
    exit(0)
}

func run(_ args: [String]) -> Never {
    let invocation: CommandInvocation
    do { invocation = try CommandLineInput.invocation(args) } catch { fail("koru: \(error)") }
    var params: [String: JSONValue] = [:]
    for (key, value) in invocation.arguments {
        switch value {
        case .string(let s): params[key] = .string(s)
        case .integer(let i): params[key] = .number(Double(i))
        case .boolean(let b): params[key] = .bool(b)
        }
    }
    let response = Bridge.authenticated().request("tools/call", .object([
        "name": .string(MCPServer.toolName(invocation.id)), "arguments": .object(params),
    ]))
    if let error = response["error"]?["message"]?.stringValue { fail("koru: \(CommandLineInput.terminalSafe(error))") }
    var isError = false
    if case .bool(true)? = response["result"]?["isError"] { isError = true }
    if case .array(let content)? = response["result"]?["content"] {
        for item in content {
            if let text = item["text"]?.stringValue { print(CommandLineInput.terminalSafe(text)) }
            if item["type"]?.stringValue == "image", let base64 = item["data"]?.stringValue, let data = Data(base64Encoded: base64) {
                let mimeType = item["mimeType"]?.stringValue ?? "image/png"
                let name = CommandLineInput.imageFileName(for: invocation.id, image: CommandImage(data: data, mimeType: mimeType))
                let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(name)
                do { try data.write(to: url) } catch { fail("koru: can't save \(name): \(error)") }
                print("Saved \(url.path)")
            }
        }
    }
    exit(isError ? 1 : 0)
}

let usage = """
    Usage:
      koru list                          every command and its arguments
      koru <command> [name=value ...]    run one, e.g. koru tabs.open example.com
      koru pair                          ask Koru for a token, once per Mac
      koru mcp                           MCP over stdio, for Claude, Codex and other agents
    """

switch arguments.first {
case "mcp": bridgeMCP()
case "pair": pair()
case "list": list()
case nil, "help", "--help", "-h": print(usage); exit(0)
default: run(arguments)
}
