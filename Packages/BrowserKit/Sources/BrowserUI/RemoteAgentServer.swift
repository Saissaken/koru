import AppKit
import BrowserCore
import Foundation
import Network
import Observation

/// Lets ChatGPT control Koru. ChatGPT reaches MCP servers only on the internet, so while the user
/// has it on, Koru answers MCP over HTTP on 127.0.0.1 and a Cloudflare quick tunnel, which the
/// user starts in Terminal, gives it a public address. Requests need the secret in the path
/// (`RemoteAccess`), and commands run as the agent "ChatGPT", with the same rules as every agent.
///
/// Koru is sandboxed and can't start `cloudflared` itself, so it copies the command, like
/// Connect Claude Code does, and reads the tunnel's address from `cloudflared`'s local metrics server.
@MainActor
final class RemoteAgentServer {
    private let agents: AgentController
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: HTTPConnection] = [:]
    private let queue = DispatchQueue(label: "koru.remote-agent-server")
    private let version: String
    /// From the live catalog each time, so the tools are the commands of the features in the app now.
    private var mcp: MCPServer { MCPServer(catalog: agents.commands, version: version) }
    private var expiry: Task<Void, Never>?
    private var watch: Task<Void, Never>?

    init(agents: AgentController) {
        self.agents = agents
        version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        observeRemoteAccess()
    }

    /// `agents.connect client=chatgpt`: turns access on (or keeps it on for another hour), then
    /// gets the tunnel's address and copies the connector address.
    func connect(window: NSWindow?) async -> CommandResult {
        agents.remoteAccess.start()
        sync()
        if let url = await TunnelProbe(port: RemoteAccess.tunnelMetricsPort).run() {
            // The tunnel is already running.
            agents.remoteAccess.setPublicURL(url)
            await showConnector(window: window)
            return CommandResult(agents.remoteAccess.connectorURL?.absoluteString ?? "Connected.")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(RemoteAccess.tunnelCommand, forType: .string)
        await AgentConnect.inform(
            String(localized: "Command copied"),
            String(localized: "Paste it in Terminal and press Return. It needs cloudflared: brew install cloudflared. Once the tunnel is up, Koru copies the address to give ChatGPT. The connection goes through Cloudflare, which can see what ChatGPT reads in Koru."),
            window: window
        )
        watchForTunnel(window: window)
        return CommandResult("Copied the tunnel command. Run it in Terminal; Koru then copies ChatGPT's connector address. The connection goes through Cloudflare, which can see what ChatGPT reads in Koru, including page text.")
    }

    // MARK: State

    /// Listens while access is on, and turns it off when its time is up.
    private func sync() {
        let access = agents.remoteAccess
        guard access.isOn, let end = access.expiresAt else {
            stopListening()
            expiry?.cancel()
            expiry = nil
            watch?.cancel()
            watch = nil
            return
        }
        startListening()
        expiry?.cancel()
        expiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow))) } catch { return }
            guard let self, !self.agents.remoteAccess.isActive() else { return }
            self.agents.remoteAccess.stop()
        }
    }

    private func observeRemoteAccess() {
        withObservationTracking {
            _ = agents.remoteAccess
        } onChange: {
            Task { @MainActor [weak self] in
                guard let self else { return }
                sync()
                observeRemoteAccess()
            }
        }
    }

    /// Asks `cloudflared` for the tunnel's address until it's up, then keeps checking in case the
    /// user restarts the tunnel and gets a new one.
    private func watchForTunnel(window: NSWindow?) {
        watch?.cancel()
        watch = Task { [weak self] in
            while let self, self.agents.remoteAccess.isActive(), !Task.isCancelled {
                let known = self.agents.remoteAccess.publicURL
                if let url = await TunnelProbe(port: RemoteAccess.tunnelMetricsPort).run(), url != known, self.agents.remoteAccess.isActive() {
                    self.agents.remoteAccess.setPublicURL(url)
                    await self.showConnector(window: window)
                }
                do { try await Task.sleep(for: .seconds(known == nil ? 2 : 15)) } catch { return }
            }
        }
    }

    private func showConnector(window: NSWindow?) async {
        guard let url = agents.remoteAccess.connectorURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        NSApp.activate()
        await AgentConnect.inform(
            String(localized: "ChatGPT can connect"),
            String(localized: "The connector address is copied. In ChatGPT, turn on Developer mode and add a custom MCP server (connector) with this address and No authentication.\n\nAnyone with this address can control Koru as an agent, in the agent profile, until you disconnect it. It turns off by itself after an hour, or when you quit Koru."),
            window: window
        )
    }

    // MARK: Listening

    private func startListening() {
        guard listener == nil else { return }
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: RemoteAccess.port)!)
            parameters.acceptLocalOnly = true
            let listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in self?.accept(connection) }
            }
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    // The port is taken: nothing would answer, so don't pretend to be on.
                    if case .failed = state { self?.agents.remoteAccess.stop() }
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            listener = nil
            agents.remoteAccess.stop()
        }
    }

    private func stopListening() {
        listener?.cancel()
        listener = nil
        for connection in connections.values { connection.close() }
        connections.removeAll()
    }

    private func accept(_ nw: NWConnection) {
        // Like the agent port: a client opening connections without end can't use up memory.
        guard listener != nil, connections.count < Self.maxConnections else { return nw.cancel() }
        let connection = HTTPConnection(nw, queue: queue)
        let key = ObjectIdentifier(connection)
        connections[key] = connection
        // One request at a time, in order, so answers go back in the order asked.
        let (requests, continuation) = AsyncStream.makeStream(of: HTTPRequest.self)
        connection.onRequest = { continuation.yield($0) }
        connection.onClose = { [weak self] in
            continuation.finish()
            self?.connections[key] = nil
        }
        Task { [weak self, weak connection] in
            for await request in requests {
                guard let self, let connection else { return }
                await self.respond(to: request, on: connection)
            }
        }
        connection.start()
    }

    /// Room for the tunnel's pool of kept-alive connections, and no more.
    private static let maxConnections = 32

    private func respond(to request: HTTPRequest, on connection: HTTPConnection) async {
        let response: HTTPResponse
        switch RemoteMCP.handle(request, access: agents.remoteAccess, mcp: mcp) {
        case .respond(let answer):
            response = answer
        case .run(let invocation, let id):
            let outcome: Result<CommandResult, any Error>
            do { outcome = .success(try await agents.run(invocation, from: .agent(RemoteAccess.clientName))) } catch { outcome = .failure(error) }
            // Turned off while the command ran: answer nothing more.
            guard agents.remoteAccess.isActive() else { return connection.close() }
            response = .json(mcp.response(to: id, result: outcome))
        }
        connection.send(response.serialized(closing: request.closesConnection), thenClose: request.closesConnection)
    }
}

/// One HTTP/1.1 connection from the tunnel. Requests may follow each other on it.
@MainActor
final class HTTPConnection {
    private let connection: NWConnection
    private let queue: DispatchQueue
    private var buffer = Data()
    private var isClosing = false
    var onRequest: ((HTTPRequest) -> Void)?
    var onClose: (() -> Void)?

    init(_ connection: NWConnection, queue: DispatchQueue) {
        self.connection = connection
        self.queue = queue
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: Task { @MainActor in self?.didClose() }
            default: break
            }
        }
        connection.start(queue: queue)
        receiveMore()
    }

    private func receiveMore() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                guard let self else { return }
                if let data { self.consume(data) }
                if isComplete || error != nil { self.close() } else { self.receiveMore() }
            }
        }
    }

    private func consume(_ data: Data) {
        guard !isClosing else { return }
        buffer.append(data)
        while !isClosing {
            switch HTTPParser.parse(buffer, maxBodySize: RemoteAccess.maxRequestSize) {
            case .incomplete:
                if buffer.count > RemoteAccess.maxRequestSize + HTTPParser.maxHeaderSize { close() }
                return
            case .request(let request, let length):
                buffer = Data(buffer.dropFirst(length))
                onRequest?(request)
            case .invalid(let response):
                isClosing = true
                buffer.removeAll()
                send(response.serialized(closing: true), thenClose: true)
            }
        }
    }

    func send(_ data: Data, thenClose: Bool = false) {
        if thenClose { isClosing = true }
        connection.send(content: data, completion: .contentProcessed { [weak self] _ in
            guard thenClose else { return }
            Task { @MainActor in self?.close() }
        })
    }

    func close() {
        isClosing = true
        connection.cancel()
        didClose()
    }

    private func didClose() {
        onClose?()
        onClose = nil
        onRequest = nil
    }
}

/// Asks `cloudflared`'s metrics server for the quick tunnel's address: `GET /quicktunnel`.
/// Plain TCP rather than URLSession, which App Transport Security keeps off plain HTTP.
/// Everything happens on its own queue; nil when nothing answers within two seconds.
private final class TunnelProbe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "koru.tunnel-probe")
    private let connection: NWConnection
    // Touched only on `queue`.
    private var buffer = Data()
    private var continuation: CheckedContinuation<URL?, Never>?

    init(port: UInt16) {
        connection = NWConnection(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
    }

    func run() async -> URL? {
        await withCheckedContinuation { continuation in
            queue.async { self.begin(continuation) }
        }
    }

    private func begin(_ continuation: CheckedContinuation<URL?, Never>) {
        self.continuation = continuation
        connection.stateUpdateHandler = { [self] state in
            switch state {
            case .ready: send()
            // Waiting means refused: cloudflared isn't running yet.
            case .waiting, .failed: finish(nil)
            default: break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 2) { [self] in finish(nil) }
    }

    private func send() {
        let request = "GET /quicktunnel HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(request.utf8), completion: .contentProcessed { [self] error in
            if error != nil { finish(nil) } else { receive() }
        })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [self] data, _, isComplete, error in
            if let data { buffer.append(data) }
            if let url = RemoteAccess.tunnelURL(fromMetricsResponse: buffer) {
                finish(url)
            } else if isComplete || error != nil || buffer.count > 65536 {
                finish(nil)
            } else {
                receive()
            }
        }
    }

    private func finish(_ url: URL?) {
        guard let continuation else { return }
        self.continuation = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        continuation.resume(returning: url)
    }
}
