#if DEBUG
import AppKit
import BrowserCore
import Foundation
import Network
import WebEngine
import WebKit

/// Agents: background tabs, their own profile, page tools and the local socket.
extension SmokeTest {
    /// Agents work in the background, can be followed and stopped, and reach Koru over the local socket.
    static func checkAgents(model: BrowserModel, server: AgentServer) async throws {
        let agent = CommandSource.agent("Smoke")
        let userTab = model.tabs.selectedID
        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]), from: agent)
        try expect(model.tabs.tabs.count == count + 1 && model.tabs.selectedID == userTab, "an agent's tab opens in the background")
        guard let agentTab = model.agents.activity.focus else { return try expect(false, "the agent has a tab") }

        let page = try await model.run(CommandInvocation(.pageRead), from: agent).text
        try expect(page.contains("Example Domain"), "page.read returns the agent tab's text")
        try expect(page.contains("\"untrusted\" : true"), "page.read marks the text as the website's")
        if let userTab { try await checkSharedTabs(model: model, agent: agent, userTab: userTab) }

        try await model.run(CommandInvocation(.agentsFollow))
        try expect(model.tabs.selectedID == agentTab, "Follow shows the agent's tab")
        try await model.run(CommandInvocation(.agentsFollow))
        if let userTab { model.select(userTab) }

        try await model.run(CommandInvocation(.agentsStop))
        do {
            try await model.run(CommandInvocation(.tabsList), from: agent)
            try expect(false, "a stopped agent is refused")
        } catch is CommandError {
            try expect(true, "a stopped agent is refused")
        }
        try await model.run(CommandInvocation(.agentsResume))
        do {
            try await model.run(CommandInvocation(.agentsResume), from: agent)
            try expect(false, "agents can't run user-only commands")
        } catch is CommandError {
            try expect(true, "agents can't run user-only commands")
        }

        // Over the socket, as the koru helper does.
        let client = model.agents.allow(named: "Smoke")
        server.start()
        try await waitUntil("the agent server listens on 127.0.0.1", timeout: .seconds(5)) { server.isReady }
        let refused = try await SocketClient.exchange([#"{"token":"wrong"}"#])
        try expect(refused.first?.contains(#""ok":false"#) == true, "a wrong token is refused (\(refused))")
        let lines = try await SocketClient.exchange([
            #"{"token":"\#(client.token)"}"#,
            #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"tabs_list","arguments":{}}}"#,
        ])
        try expect(lines.count == 3 && lines[0].contains(#""ok":true"#), "the right token is accepted (\(lines.prefix(1)))")
        try expect(lines[2].contains("example.org") && lines[2].contains(#"\"isAgentTab\" : true"#), "MCP tools/call works over the socket")
        model.agents.revoke(client.id)
        server.stop()

        try await model.run(CommandInvocation(.tabsClose, ["id": .string(agentTab.uuidString)]), from: agent)
        try expect(model.tabs.tabs.count == count, "the agent closes its tab")
    }

    /// With a profile of their own, agents never see or touch the user's tabs; Follow goes there.
    static func checkAgentProfile(model: BrowserModel) async throws {
        let agent = CommandSource.agent("Smoke")
        let userProfile = model.activeProfile.id
        let userTabs = model.tabs.tabs.map(\.id)
        let userSelected = model.tabs.selectedID

        try await model.run(CommandInvocation(.agentsProfile, ["profile": .string("new")]))
        guard let agentProfile = model.agentProfile else { return try expect(false, "agents.profile new makes an agent profile") }
        try expect(model.activeProfile.id == userProfile && agentProfile.id != userProfile, "a new agent profile doesn't switch yours")

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]), from: agent)
        try expect(model.tabs.tabs.map(\.id) == userTabs && model.tabs.selectedID == userSelected, "an agent in its own profile leaves your tabs alone")
        let listed = try await model.run(CommandInvocation(.tabsList), from: agent).text
        try expect(listed.contains("example.org") && !userTabs.contains { listed.contains($0.uuidString) }, "agents list only their profile's tabs")
        let page = try await model.run(CommandInvocation(.pageRead), from: agent).text
        try expect(page.contains("Example Domain"), "page.read works in the agent profile")

        do {
            try await model.run(CommandInvocation(.agentsProfile, ["profile": .string("active")]), from: agent)
            try expect(false, "agents can't change their profile")
        } catch is CommandError {
            try expect(true, "agents can't change their profile")
        }

        try await model.run(CommandInvocation(.agentsFollow))
        try expect(model.activeProfile.id == agentProfile.id && model.tabs.selectedID == model.agents.activity.focus, "Follow shows the agent profile")
        try await model.run(CommandInvocation(.agentsFollow))
        model.switchProfile(to: userProfile)

        try await model.run(CommandInvocation(.agentsProfile, ["profile": .string("active")]))
        try expect(model.agentProfile == nil && model.agents.activity.focus == nil, "agents go back to the active profile")
        await model.deleteProfile(agentProfile.id)
    }

    /// Agents find, type, click, scroll and take screenshots in a background tab, and the user's tab never changes.
    static func checkPageTools(model: BrowserModel) async throws {
        let agent = CommandSource.agent("Smoke")
        let userTab = model.tabs.selectedID
        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)]), from: agent)
        guard let tab = model.agents.activity.focus else { return try expect(false, "the agent has a tab for page tools") }
        let page = model.page(for: tab)
        try await waitUntil("the agent's page loads") { page.state.isLoading == false && page.state.url != nil }
        page.webView.loadHTMLString("""
            <!doctype html><title>Page tools</title>
            <h1>Page tools</h1>
            <label for="email">Email</label> <input id="email">
            <button onclick="document.title = 'clicked ' + document.getElementById('email').value">Go</button>
            <a href="https://example.org/" target="_blank">Open elsewhere</a>
            <button onclick="setTimeout(() => document.body.insertAdjacentHTML('beforeend', '<p>Arrived late</p>'), 600)">Later</button>
            <div style="height: 5000px"></div><p>The end</p>
            """, baseURL: URL(string: "https://example.com/"))
        try await waitUntil("the test page loads") { page.state.title == "Page tools" && !page.state.isLoading }

        func run(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) async throws -> CommandResult {
            try await model.run(CommandInvocation(id, arguments), from: agent)
        }
        let outline = try await run(.pageSnapshot).text
        try expect(outline.contains("heading \\\"Page tools\\\"") && outline.contains("button \\\"Go\\\" [ref=e"),
                   "page.snapshot outlines the page with refs (\(outline.prefix(800)))")
        let found = try await run(.pageFind).text
        try expect(found.contains("\"ref\"") && found.contains("Email"), "page.find lists the fields and buttons (\(found.prefix(300)))")

        let typed = try await run(.pageType, ["field": .string("Email"), "text": .string("agent@example.com")]).text
        try expect(typed.contains("agent@example.com"), "page.type fills a field by its label (\(typed.prefix(300)))")

        _ = try await run(.pageClick, ["text": .string("Go")])
        try await waitUntil("page.click presses a button") { page.state.title == "clicked agent@example.com" }
        try expect(model.tabs.selectedID == userTab, "page tools never change the user's tab")

        let pressed = try await run(.pagePress, ["key": .string("Tab"), "selector": .string("#email")]).text
        try expect(pressed.contains("focused"), "page.press Tab moves the focus (\(pressed.prefix(300)))")
        _ = try await run(.pageClick, ["text": .string("Later")])
        let waited = try await run(.pageWait, ["text": .string("Arrived late")]).text
        try expect(waited.contains("\"found\""), "page.wait sees words that show later (\(waited.prefix(300)))")
        do {
            _ = try await run(.pageWait, ["text": .string("Never shows"), "timeout": .integer(1)])
            try expect(false, "page.wait gives up when time is up")
        } catch let error as CommandError {
            try expect(error.description.contains("didn't show"), "page.wait says what didn't show")
        }

        let scrolled = try await run(.pageScroll, ["direction": .string("bottom")]).text
        try expect(scrolled.contains("\"atBottom\" : true"), "page.scroll reaches the bottom (\(scrolled.prefix(300)))")
        let intoView = try await run(.pageScroll, ["selector": .string("#email")]).text
        try expect(intoView.contains("scrolledTo"), "page.scroll brings an element into view")

        let shot: CommandResult
        do { shot = try await run(.pageScreenshot) } catch { throw Failure(description: "page.screenshot of a background tab failed: \(error)") }
        let jpeg = shot.images.first?.data ?? Data()
        try expect(jpeg.count > 1000 && jpeg.starts(with: [0xFF, 0xD8]), "page.screenshot returns a JPEG of a background tab (\(jpeg.count) bytes)")

        let png: [UInt8] = [0x89, 0x50, 0x4E, 0x47]
        let elementStart = ContinuousClock.now
        let element = try await run(.screenshotCapture, ["mode": .string("element"), "selector": .string("button")])
        let elementPNG = element.images.first?.data ?? Data()
        try expect(elementPNG.starts(with: png), "screenshot.capture mode=element returns a PNG (\(elementPNG.count) bytes, \(ContinuousClock.now - elementStart))")
        try expect(NSPasteboard.general.data(forType: .png) == elementPNG, "screenshot.capture copies the PNG to the clipboard")
        let full = try await run(.screenshotCopyPage)
        let fullPNG = full.images.first?.data ?? Data()
        let fullSize = NSBitmapImageRep(data: fullPNG).map { ($0.pixelsWide, $0.pixelsHigh) } ?? (0, 0)
        try expect(fullPNG.starts(with: png) && fullSize.1 > fullSize.0, "screenshot.copyPage takes the whole long page (\(fullSize.0)×\(fullSize.1))")
        try expect(model.tabs.selectedID == userTab, "screenshots of an agent's tab don't change the user's tab")

        do {
            _ = try await run(.pageClick, ["ref": .string("e999")])
            try expect(false, "an unknown ref is refused")
        } catch let error as CommandError {
            try expect(error.description.contains("page_find"), "an unknown ref is refused with a hint")
        }

        // Links that open a new window stay in the background as agent tabs.
        let before = model.tabs.tabs.count
        _ = try await run(.pageClick, ["text": .string("Open elsewhere")])
        try? await Task.sleep(for: .seconds(1))
        let opened = model.tabs.tabs.count > before
        say("  · a new window from an agent click \(opened ? "opened in the background" : "was blocked")")
        try expect(model.tabs.selectedID == userTab, "a new window from an agent tab doesn't take the user's view")
        for id in model.agents.activity.tabs where model.tabs.tab(id) != nil {
            try await model.run(CommandInvocation(.tabsClose, ["id": .string(id.uuidString)]), from: agent)
        }
        try expect(model.tabs.tabs.count == count, "the agent closes its tabs")
    }

    /// A tiny line-based client for the agent socket.
    enum SocketClient {
        static func exchange(_ lines: [String]) async throws -> [String] {
            let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: AgentBridge.port)!, using: .tcp)
            connection.start(queue: .main)
            defer { connection.cancel() }
            var received: [String] = []
            var framer = AgentBridge.LineFramer()
            var pending: [Data] = []
            for line in lines {
                try await send(Data((line + "\n").utf8), on: connection)
                while pending.isEmpty {
                    let chunk = try await receive(on: connection)
                    if chunk.isEmpty { return received }
                    pending += framer.append(chunk)
                }
                received.append(String(decoding: pending.removeFirst(), as: UTF8.self))
            }
            return received
        }

        private static func send(_ data: Data, on connection: NWConnection) async throws {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error { c.resume(throwing: error) } else { c.resume() }
                })
            }
        }

        private static func receive(on connection: NWConnection) async throws -> Data {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, any Error>) in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, error in
                    if let error { c.resume(throwing: error) } else { c.resume(returning: data ?? Data()) }
                }
            }
        }
    }
}
#endif
