import AppKit
import BrowserCore
import WebKit

/// A frame of a page that said hello in the agents' script world.
struct AgentFrame {
    let number: Int
    let info: WKFrameInfo
}

/// Hears each frame's hello (`PageFrames.helloScript`) and tells its page. One for the app, since a
/// user content controller is shared by a profile's pages.
@MainActor
final class AgentFrameListener: NSObject, WKScriptMessageHandler {
    static let shared = AgentFrameListener()
    let pages = NSMapTable<WKWebView, PageController>.weakToWeakObjects()

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let webView = message.webView, let page = pages.object(forKey: webView) else { return }
        page.frameSaidHello(message.frameInfo)
    }
}

/// Agents' page tools across the page's frames, with real input where WebKit takes it.
/// The page itself is frame 0; every other frame, cross-origin ones too, runs the same script on
/// its own, and `PageFrames` combines what they answer.
extension PageController {
    static let maxAgentFrames = 64

    /// Lets agents' tools reach every frame of the pages that use `controller`. Call it again after
    /// removing all user scripts.
    ///
    /// Both scripts run in the page signals' world, which every frame has anyway, so a page load
    /// makes no world for agents (P17 in the performance audit). The agents' world is made in a
    /// frame only when a tool runs there, so `page.read` from ⌘T, the CLI or an agent still
    /// reaches every frame, of pages loaded before too.
    public static func installAgentTools(in controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: PageFrames.messageName, contentWorld: signalsWorld)
        controller.add(AgentFrameListener.shared, contentWorld: signalsWorld, name: PageFrames.messageName)
        controller.addUserScript(WKUserScript(source: PageFrames.helloScript, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: signalsWorld))
        // page.network: room for a page's first requests, not only WebKit's default 250. Worlds
        // share the page's timeline, so the agents' world reads what this keeps.
        controller.addUserScript(WKUserScript(source: NetworkReport.bufferScript, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: signalsWorld))
    }

    /// Whether a user script is the agents' own, not a feature's.
    public static func isAgentScript(_ script: WKUserScript) -> Bool {
        script.source == PageFrames.helloScript || script.source == NetworkReport.bufferScript
    }

    func frameSaidHello(_ info: WKFrameInfo) {
        guard !info.isMainFrame else { return }
        agentFrames.append(AgentFrame(number: nextAgentFrame, info: info))
        nextAgentFrame += 1
        if agentFrames.count > Self.maxAgentFrames { agentFrames.removeFirst(agentFrames.count - Self.maxAgentFrames) }
    }

    private func forgetFrame(_ number: Int) {
        agentFrames.removeAll { $0.number == number }
    }

    // MARK: Running the script

    /// Runs the agents' script in frame `number`. A frame WebKit can't reach any more is forgotten.
    private func runStep(_ input: String, in number: Int, timeout: Duration = .seconds(15)) async throws -> String {
        guard number != 0 else { return try await runAgentScript(PageAction.script, input: input, timeout: timeout) }
        guard let frame = agentFrames.first(where: { $0.number == number }) else { throw AgentError.frameGone }
        do {
            return try await runAgentScript(PageAction.script, input: input, in: frame.info, timeout: timeout)
        } catch let error as AgentError {
            throw error
        } catch {
            forgetFrame(number)
            throw error
        }
    }

    /// Every frame's answer to one input, by frame number. A frame reached twice answers once;
    /// frames that don't answer within a few seconds are left out.
    func everyFrame(_ input: String, mainTimeout: Duration = .seconds(15)) async -> [Int: JSONValue] {
        let numbers = [0] + agentFrames.map(\.number)
        var answers: [Int: JSONValue] = [:]
        // Main-actor tasks instead of a task group: they still run side by side (each waits on
        // WebKit), and the region isolation checker can't follow `addTask` closures here.
        let tasks = numbers.map { number in
            Task { @MainActor in
                let raw = try? await self.runStep(input, in: number, timeout: number == 0 ? mainTimeout : .seconds(3))
                return raw.flatMap(PageAction.answer)
            }
        }
        for (number, task) in zip(numbers, tasks) {
            if let answer = await task.value { answers[number] = answer }
        }
        for number in PageFrames.duplicates(in: answers) {
            answers[number] = nil
            forgetFrame(number)
        }
        return answers
    }

    /// Where an action happens: a frame, and the element's ref there (nil: the frame finds the target itself).
    struct Spot {
        var frame: Int
        var element: String?
    }

    /// Runs one step in the spot's frame and reads its details. Errors name the agent's refs, like `f2:e5`.
    private func step(_ input: String, at spot: Spot) async throws -> [String: JSONValue] {
        let raw: String
        do {
            raw = try await runStep(input, in: spot.frame)
        } catch let error where spot.frame != 0 && (error as? AgentError) != .timedOut {
            throw CommandError.unavailable(Self.gone(spot))
        }
        do {
            return try PageAction.details(from: raw)
        } catch CommandError.unavailable(let reason) where spot.frame != 0 {
            guard let element = spot.element else { throw CommandError.unavailable(reason) }
            throw CommandError.unavailable(reason.replacingOccurrences(of: "Ref \(element) ", with: "Ref \(PageRef(frame: spot.frame, element: element)) "))
        }
    }

    /// One step at a ref, found again when the page has replaced that element (Wikipedia swaps its
    /// search field for a new one on focus). Only when the agent named the target by selector or
    /// words: a ref of its own that is gone stays an error, since the element it meant is gone.
    private func stepRefinding(_ action: PageAction, element: String?, phase: PageStep? = nil,
                               target: PageTarget?, at spot: Spot) async throws -> [String: JSONValue] {
        do {
            return try await step(action.input(element: element, step: phase), at: spot)
        } catch CommandError.unavailable(let reason) where element != nil && target?.isEmpty == false && target?.ref == nil
                    && reason.contains(" is gone;") {
            return try await step(action.input(element: nil, step: phase), at: Spot(frame: spot.frame))
        }
    }

    private static func gone(_ spot: Spot) -> String {
        guard let element = spot.element else { return "That frame is gone; the page changed. Run page_find again." }
        return "Ref \(PageRef(frame: spot.frame, element: element)) is gone; the page changed. Run page_find again."
    }

    /// The frame and element a target points at. Without a ref, every frame looks and the best match wins.
    private func locate(_ target: PageTarget) async throws -> Spot {
        if let text = target.ref {
            guard let ref = PageRef(text) else { throw CommandError.invalidValue("ref (like e12 or f2:e12)", text) }
            let spot = Spot(frame: ref.frame, element: ref.element)
            guard ref.frame == 0 || agentFrames.contains(where: { $0.number == ref.frame }) else { throw CommandError.unavailable(Self.gone(spot)) }
            return spot
        }
        guard !agentFrames.isEmpty else { return Spot(frame: 0) }
        let answers = await everyFrame(PageAction.locateInput(target))
        let merged = try PageFrames.mergeFind(answers, limit: 1)
        // Nothing anywhere: the page itself says so.
        guard let ref = PageFrames.first(in: merged) else { return Spot(frame: 0) }
        return Spot(frame: ref.frame, element: ref.element)
    }

    /// The frame that has the focus, for typing without a target.
    private func focusedSpot() async -> Spot {
        guard !agentFrames.isEmpty else { return Spot(frame: 0) }
        let layouts = PageFrames.layouts(await everyFrame(PageAction.layoutInput))
        return Spot(frame: PageFrames.focusedFrame(in: layouts))
    }

    /// The answer as the agent sees it: refs and boxes that work from the page itself.
    private func finished(_ details: [String: JSONValue], at spot: Spot) async -> [String: JSONValue] {
        guard spot.frame != 0 else { return PageFrames.adjust(details, frame: 0, layouts: [:]) }
        let layouts = PageFrames.layouts(await everyFrame(PageAction.layoutInput))
        return PageFrames.adjust(details, frame: spot.frame, layouts: layouts)
    }

    // MARK: Actions

    /// Does what an agent asked, in whichever frame holds the element, and answers the details.
    public func perform(_ action: PageAction) async throws -> [String: JSONValue] {
        switch action {
        case .find(_, _, let limit):
            let answers = await everyFrame(action.input)
            guard case .object(let details) = try PageFrames.mergeFind(answers, limit: limit) else { return [:] }
            return details
        case .click(let target, let trusted):
            return try await click(action, target, trusted: trusted)
        case .type(let text, let target, _, let submit, let trusted):
            return try await type(action, text: text, target: target, submit: submit, trusted: trusted)
        case .scroll(let direction, _, let target):
            return try await scroll(action, direction: direction, target: target)
        case .press(_, let target):
            // Events made in the page, in whichever frame holds the target or the focus.
            let spot: Spot
            if let target { spot = try await locate(target) } else { spot = await focusedSpot() }
            let details = try await stepRefinding(action, element: spot.element, target: target, at: spot)
            return await finished(details, at: spot)
        }
    }

    /// The payment or sign-in form an action would send, so the person is asked first. Nil when it
    /// sends neither, or the page can't tell (then `perform` says what went wrong).
    public func sensitiveForm(sentBy action: PageAction) async -> SensitiveForm? {
        guard action.mayNavigate else { return nil }
        let target: PageTarget?
        switch action {
        case .click(let clicked, _): target = clicked
        case .type(_, let field, _, _, _): target = field
        case .press(_, let pressed): target = pressed
        case .find, .scroll: return nil
        }
        let spot: Spot
        if let target {
            guard let found = try? await locate(target) else { return nil }
            spot = found
        } else {
            spot = await focusedSpot()
        }
        guard let input = action.sendsInput(element: spot.element),
              let raw = try? await runStep(input, in: spot.frame, timeout: .seconds(5)) else { return nil }
        return SensitiveForm(answer: PageAction.answer(raw))
    }

    /// Asks the page every `PageWait.interval` until the wait is met or its time is up. Words and
    /// elements count in every frame, while the page loads too; settling needs the page loaded.
    public func wait(for wait: PageWait) async throws -> [String: JSONValue] {
        let clock = ContinuousClock()
        let start = clock.now
        let deadline = start + wait.timeout
        let waited = { () -> JSONValue in
            let d = clock.now - start
            let seconds = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
            return .number((seconds * 10).rounded() / 10)
        }
        while true {
            if let agentDialog { throw CommandError.unavailable(agentDialog.blockingReason) }
            if wait.isSettle {
                if !state.isLoading, state.url != nil,
                   let raw = try? await runStep(wait.probeInput, in: 0, timeout: .seconds(3)),
                   PageWait.isSettled(PageAction.answer(raw)) {
                    return ["settled": .bool(true), "waited": waited()]
                }
            } else {
                let answers = await everyFrame(wait.probeInput, mainTimeout: .seconds(3))
                do {
                    let merged = try PageFrames.mergeFind(answers, limit: 1)
                    if wait.isMet(byFind: merged) {
                        var details: [String: JSONValue] = ["waited": waited()]
                        if wait.gone {
                            details["gone"] = .bool(true)
                        } else if case .array(let elements)? = merged["elements"], let first = elements.first {
                            details["found"] = first
                        }
                        return details
                    }
                } catch CommandError.unavailable(let reason) where reason.contains("CSS selector") {
                    throw CommandError.unavailable(reason)
                } catch {
                    // The page is between documents; look again.
                }
            }
            guard clock.now + PageWait.interval < deadline else { break }
            try await Task.sleep(for: PageWait.interval)
        }
        if wait.isSettle, !state.isLoading {
            return ["settled": .bool(false), "waited": waited(), "note": .string("The page has loaded but keeps changing.")]
        }
        throw CommandError.unavailable(wait.timedOut(after: Int(wait.timeout.components.seconds)))
    }

    /// A real click when the element is what's on top at its middle, else events made in the page.
    private func click(_ action: PageAction, _ target: PageTarget, trusted: Bool) async throws -> [String: JSONValue] {
        var spot = try await locate(target)
        if trusted, webView.magnification == 1 {
            let lent = lendWindow()
            defer { giveBack(lent) }
            if lent != nil { try? await Task.sleep(for: .milliseconds(50)) }
            var details = try await stepRefinding(action, element: spot.element, phase: .prepare, target: target, at: spot)
            if let ref = details["clicked"]?["ref"]?.stringValue { spot.element = ref }
            if details["hit"] == .bool(true), let point = PagePoint(details["point"]) {
                switch await pressNatively(at: point, in: spot.frame, token: details["token"]?.stringValue) {
                case true?:
                    details["trusted"] = .bool(true)
                    return await finished(details, at: spot)
                case nil:
                    // Sent, but the page was too busy to say it saw it: clicking again could click twice.
                    details["trusted"] = .bool(true)
                    details["confirmed"] = .bool(false)
                    return await finished(details, at: spot)
                case false?:
                    break
                }
            }
        }
        var details = try await stepRefinding(action, element: spot.element, target: target, at: spot)
        if trusted { details["trusted"] = .bool(false) }
        return await finished(details, at: spot)
    }

    /// Types with the Mac's text input after the page focused and selected the field, then checks
    /// the field holds what it should; if not, the page sets it. Return is a real key press too.
    private func type(_ action: PageAction, text: String, target: PageTarget?, submit: Bool, trusted: Bool) async throws -> [String: JSONValue] {
        var spot: Spot
        if let target { spot = try await locate(target) } else { spot = await focusedSpot() }
        if trusted, !text.isEmpty {
            let lent = lendWindow()
            defer { giveBack(lent) }
            if lent != nil { try? await Task.sleep(for: .milliseconds(50)) }
            let prepared = try await stepRefinding(action, element: spot.element, phase: .prepare, target: target, at: spot)
            // A list box: the option is chosen already.
            guard prepared["ready"] == .bool(true), let element = prepared["ref"]?.stringValue else { return await finished(prepared, at: spot) }
            spot.element = element
            insertNatively(text)
            let details = try await stepRefinding(action, element: element, phase: .finish, target: target, at: spot)
            if submit {
                var pressed = false
                if details["trusted"] == .bool(true), pressReturn() {
                    // Not confirmed by a busy page: pressing Return again could submit twice.
                    pressed = await confirm(in: spot.frame, token: details["token"]?.stringValue) != false
                }
                if !pressed { _ = try await step(PageAction.submitInput(element: element), at: spot) }
            }
            return await finished(details, at: spot)
        }
        var details = try await stepRefinding(action, element: spot.element, target: target, at: spot)
        if trusted { details["trusted"] = .bool(false) }
        return await finished(details, at: spot)
    }

    private func scroll(_ action: PageAction, direction: ScrollDirection?, target: PageTarget?) async throws -> [String: JSONValue] {
        var spot = Spot(frame: 0)
        if let target { spot = try await locate(target) }
        let details = try await step(action.input(element: spot.element), at: spot)
        if spot.frame != 0, direction == nil, let center = PagePoint(centerOf: details["scrolledTo"]?["box"]) {
            // Bring the frame's element into the page's own view too.
            let layouts = PageFrames.layouts(await everyFrame(PageAction.layoutInput))
            _ = await reveal(center, from: spot.frame, in: layouts)
        }
        return await finished(details, at: spot)
    }

    // MARK: Real input

    /// Scrolls each frame around `frame` until `point` (in the frame's viewport) shows, and answers
    /// where it is in the main viewport. Nil when something covers it or Koru can't tell.
    private func reveal(_ point: PagePoint, from frame: Int, in layouts: [Int: PageFrameLayout]) async -> PagePoint? {
        guard let path = layouts[frame]?.path else { return nil }
        var point = point
        for depth in path.indices.reversed() {
            guard let parent = PageFrames.frame(at: Array(path[..<depth]), in: layouts),
                  let raw = try? await runStep(PageAction.revealInput(child: path[depth], point: point), in: parent),
                  let details = try? PageAction.details(from: raw), details["hit"] == .bool(true),
                  let next = PagePoint(details["point"]) else { return nil }
            point = next
        }
        return point
    }

    /// Mouse events straight to the web view: no window comes forward and the pointer doesn't
    /// move. True once the element saw them, nil when the page was too busy to say (`confirm`).
    private func pressNatively(at point: PagePoint, in frame: Int, token: String?) async -> Bool? {
        var point = point
        if frame != 0 {
            let layouts = PageFrames.layouts(await everyFrame(PageAction.layoutInput))
            guard let shown = await reveal(point, from: frame, in: layouts) else { return false }
            point = shown
        }
        let size = webView.bounds.size
        guard let window = webView.window,
              let local = PageFrames.viewPoint(point, zoom: Double(webView.pageZoom), width: Double(size.width), height: Double(size.height)) else { return false }
        let y = webView.isFlipped ? local.y : Double(size.height) - local.y
        let location = webView.convert(CGPoint(x: local.x, y: y), to: nil)
        let types: [NSEvent.EventType] = [.mouseMoved, .leftMouseDown, .leftMouseUp]
        for type in types {
            guard let event = NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                clickCount: type == .mouseMoved ? 0 : 1, pressure: type == .leftMouseDown ? 1 : 0
            ) else { return false }
            switch type {
            case .mouseMoved: webView.mouseMoved(with: event)
            case .leftMouseDown: webView.mouseDown(with: event)
            default: webView.mouseUp(with: event)
            }
        }
        return await confirm(in: frame, token: token)
    }

    /// Text into whatever the page focused, as the keyboard or an input method would send it.
    private func insertNatively(_ text: String) {
        guard let input = (webView as NSView) as? any NSTextInputClient else { return }
        input.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    /// Return, as a key press sent straight to the web view.
    private func pressReturn() -> Bool {
        guard let window = webView.window else { return false }
        let types: [NSEvent.EventType] = [.keyDown, .keyUp]
        for type in types {
            guard let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                isARepeat: false, keyCode: 36
            ) else { return false }
            if type == .keyDown { webView.keyDown(with: event) } else { webView.keyUp(with: event) }
        }
        return true
    }

    /// Waits up to half a second for the watched element to see the real input. A frame that went
    /// away or moved to another page took the input somewhere: that counts, and so does a dialog
    /// the input opened, since the page runs no script until it's answered. A page too busy to
    /// answer gets one longer wait, then nil: the input was sent, but nobody saw it land.
    private func confirm(in frame: Int, token: String?) async -> Bool? {
        var wait: Duration = .seconds(2)
        for _ in 0..<10 {
            try? await Task.sleep(for: .milliseconds(50))
            do {
                let raw = try await runStep(PageAction.confirmInput(token: token), in: frame, timeout: wait)
                if PageAction.answer(raw)?["seen"] == .bool(true) { return true }
            } catch AgentError.timedOut {
                if agentDialog != nil { return true }
                guard wait < .seconds(6) else { return nil }
                wait = .seconds(6)
            } catch {
                return true
            }
        }
        return false
    }
}
