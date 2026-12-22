import AppKit
import BrowserCore
import Foundation
import Network

/// Lets agents control Koru over MCP. Listens on 127.0.0.1 only, and only while some app is
/// connected. Each connection starts with a hello carrying that app's token; after that every
/// line is an MCP message. The `koru` helper bridges an agent's stdio to this socket.
@MainActor
final class AgentServer {
    private let agents: AgentController
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: AgentConnection] = [:]
    private let queue = DispatchQueue(label: "koru.agent-server")
    private let version: String
    /// From the live catalog each time, so the tools are the commands of the features in the app now.
    private var mcp: MCPServer { MCPServer(catalog: agents.commands, version: version) }
    private var isAsking = false
    /// After the user says no, new pairing requests are refused for a while, so a local process
    /// can't keep putting the question back in front of them.
    private var quietUntil = Date.distantPast

    init(agents: AgentController) {
        self.agents = agents
        version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    var isListening: Bool { listener != nil }
    /// True once the socket is bound and accepting connections.
    private(set) var isReady = false

    /// Starts or stops listening to match whether any app is allowed.
    func update() {
        if agents.access.clients.isEmpty { stop() } else { start() }
    }

    func start() {
        guard listener == nil else { return }
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: AgentBridge.port)!)
            parameters.acceptLocalOnly = true
            let listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in self?.accept(connection) }
            }
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    switch state {
                    case .ready: self?.isReady = true
                    case .failed: self?.stop()
                    default: break
                    }
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            listener = nil
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isReady = false
        for connection in connections.values { connection.close() }
        connections.removeAll()
    }

    /// Revoking access closes the connections that used it.
    func dropClients(notIn access: AgentAccess) {
        for (key, connection) in connections where connection.client.map({ access.client(token: $0.token) == nil }) ?? false {
            connection.close()
            connections[key] = nil
        }
    }

    private func accept(_ nw: NWConnection) {
        // A page or app opening connections without end can't use up memory.
        guard connections.count < Self.maxConnections else { return nw.cancel() }
        let connection = AgentConnection(nw, queue: queue)
        let key = ObjectIdentifier(connection)
        connections[key] = connection
        // One line at a time, in order: the hello must finish before the first request.
        let (lines, continuation) = AsyncStream.makeStream(of: Data.self)
        connection.onLine = { continuation.yield($0) }
        connection.onClose = { [weak self, weak connection] in
            continuation.finish()
            self?.connections[key] = nil
            // The agent is gone; its tabs stay, and its app's next connection picks up there.
            if let self, let connection, let client = connection.client {
                agents.activity.forget(AgentID(client.name, connection: connection.id))
            }
        }
        Task { [weak self, weak connection] in
            for await line in lines {
                guard let self, let connection else { return }
                await self.receive(line, on: connection)
            }
        }
        connection.start()
        // A connection that doesn't say hello soon is closed, unless the user is being asked about it.
        Task { [weak connection] in
            try? await Task.sleep(for: .seconds(5))
            if let connection, connection.client == nil, !connection.isPairing { connection.close() }
        }
    }

    private static let maxConnections = 16
    /// Requests one connection may have running at once.
    private static let maxRequests = 16

    private func receive(_ line: Data, on connection: AgentConnection) async {
        // After a refused hello nothing else is read: a web page posting to this port could
        // otherwise hide a hello in the body of its request.
        guard !connection.isRefused else { return }
        guard let client = connection.client else { return await hello(line, on: connection) }
        switch mcp.receive(line) {
        case .reply(let data):
            connection.send(data)
        case .run(let invocation, let id):
            // Requests run side by side, so a slow page tool doesn't hold up the agent's next call.
            // A request the agent cancels gets no answer (MCP's rule for cancelled requests).
            guard connection.requests.count < Self.maxRequests else {
                let busy = CommandError.unavailable("Too many requests at once. Wait for an answer first.")
                return connection.send(mcp.response(to: id, result: .failure(busy)))
            }
            let source = CommandSource.agent(client.name, connection: connection.id)
            connection.requests[id]?.cancel()
            connection.requests[id] = Task { [weak self, weak connection] in
                guard let self else { return }
                let outcome: Result<CommandResult, any Error>
                do { outcome = .success(try await agents.run(invocation, from: source)) } catch { outcome = .failure(error) }
                guard !Task.isCancelled, let connection else { return }
                connection.requests[id] = nil
                connection.send(mcp.response(to: id, result: outcome))
            }
        case .cancel(let id):
            connection.requests.removeValue(forKey: id)?.cancel()
        case .none:
            break
        }
    }

    private func hello(_ line: Data, on connection: AgentConnection) async {
        guard AgentBridge.looksLikeHello(line), let hello = try? JSONDecoder().decode(AgentBridge.Hello.self, from: line) else {
            return refuse(connection, "Expected a hello.")
        }
        if let token = hello.token {
            guard let client = agents.access.client(token: token) else {
                return refuse(connection, "Koru doesn't know this token. Connect again from Koru: Settings › Agents.")
            }
            connection.client = client
            connection.send(reply(AgentBridge.Reply(ok: true)))
        } else if let name = hello.pair.map(Self.displayName), !name.isEmpty {
            // One question at a time: nobody can stack prompts until one gets a stray Return.
            guard !isAsking else { return refuse(connection, "Koru is already asking about another app. Try again in a moment.") }
            guard Date() >= quietUntil else { return refuse(connection, "The user just said no. Try again in a minute.") }
            // A locked window doesn't ask: whoever is at the Mac could allow an app that then
            // reads the profile once it's unlocked (PLK-3).
            guard !agents.isLocked else { return refuse(connection, "Koru is locked. Try again once the user unlocks it.") }
            isAsking = true
            connection.isPairing = true
            let allowed = await askToAllow(name)
            isAsking = false
            connection.isPairing = false
            guard allowed else {
                quietUntil = Date().addingTimeInterval(60)
                return refuse(connection, "The user didn't allow it.")
            }
            let client = agents.allow(named: name)
            connection.client = client
            connection.send(reply(AgentBridge.Reply(ok: true, token: client.token)))
        } else {
            refuse(connection, "Expected a token.")
        }
    }

    /// The name an app gives itself, as one plain line: no control or direction characters that
    /// could add made-up text to the question.
    private static func displayName(_ raw: String) -> String {
        let plain = raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0) }
        return String(String(plain).trimmingCharacters(in: .whitespaces).prefix(60))
    }

    private func askToAllow(_ name: String) async -> Bool {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "Allow “\(name)” to control Koru?")
        // Say where the app will work: the agents' own profile when there is one.
        alert.informativeText = if let profile = agents.agentProfile {
            String(localized: "It will be able to open, read and close tabs in the profile “\(profile.name)”, with only that profile’s sign-ins. You can stop it at any time, and revoke it in Settings › Agents.")
        } else {
            String(localized: "It will be able to open, read and close tabs in your active profile, with your sign-ins. You can stop it at any time, and revoke it in Settings › Agents.")
        }
        alert.addButton(withTitle: String(localized: "Allow"))
        alert.addButton(withTitle: String(localized: "Don’t Allow"))
        // A sheet on the window, so the question never blocks the whole app; app-modal only with no window open.
        let response: NSApplication.ModalResponse = if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            await alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
        return response == .alertFirstButtonReturn
    }

    private func refuse(_ connection: AgentConnection, _ message: String) {
        connection.isRefused = true
        // Close only once the answer is out; cancelling right away would drop it.
        connection.send(reply(AgentBridge.Reply(ok: false, error: message)), thenClose: true)
    }

    private func reply(_ value: AgentBridge.Reply) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }
}

/// One newline-delimited connection.
@MainActor
final class AgentConnection {
    private let connection: NWConnection
    private let queue: DispatchQueue
    private var framer = AgentBridge.LineFramer()
    /// The first line was seen; only it can be the hello.
    private var sawFirstLine = false
    /// The first line couldn't be a hello: nothing more is read.
    private var ignoresInput = false
    /// Each connection is its own agent, with its own tab.
    let id = UUID()
    var client: AgentClient?
    /// The hello was refused: the connection closes once the answer is out, and reads nothing more.
    var isRefused = false
    /// The user is being asked whether to allow this app.
    var isPairing = false
    /// Requests still running, by MCP request id, so the agent can cancel one.
    var requests: [JSONValue: Task<Void, Never>] = [:]
    var onLine: ((Data) -> Void)?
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
        guard !ignoresInput else { return }
        for line in framer.append(data) {
            // A first line that can't be a hello (a web page's HTTP request) is the last one read:
            // it gets its refusal, and the rest of the request is dropped unread.
            if client == nil, !sawFirstLine {
                sawFirstLine = true
                if !AgentBridge.looksLikeHello(line) { ignoresInput = true }
            }
            onLine?(line)
            if ignoresInput { return }
        }
        // Before the hello only a short line is expected.
        if framer.pendingCount > (client == nil ? AgentBridge.maxHelloLength : AgentBridge.maxLineLength) { close() }
    }

    func send(_ data: Data, thenClose: Bool = false) {
        var line = data
        line.append(UInt8(ascii: "\n"))
        connection.send(content: line, completion: .contentProcessed { [weak self] _ in
            guard thenClose else { return }
            Task { @MainActor in self?.close() }
        })
    }

    func close() {
        connection.cancel()
        didClose()
    }

    private func didClose() {
        for request in requests.values { request.cancel() }
        requests = [:]
        onClose?()
        onClose = nil
        onLine = nil
    }
}
