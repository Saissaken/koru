import AppKit
import BrowserCore
import WebKit

/// A page's `alert`, `confirm` or `prompt` while an agent works in it and nobody sees it. The page
/// waits, as it would for a person, until the agent answers with `page.dialog`, or for
/// `AgentDialog.timeout` at most, then gets Cancel. Before, it got Cancel at once, so a "Delete
/// this?" an agent clicked did nothing and the agent couldn't tell why.
extension PageController {
    /// Keeps the page waiting for the agent's answer. Agents' scripts running now stop with the
    /// reason, since the page can't answer them until the dialog is gone.
    func waitForAgent(_ dialog: AgentDialog) async -> AgentDialogAnswer {
        // One at a time: a frame's dialog while the page's waits gets Cancel.
        guard agentDialog == nil else { return .dismiss }
        agentDialog = dialog
        agentDialogNumber += 1
        let number = agentDialogNumber
        let running = stopAgentScripts.values
        stopAgentScripts = [:]
        for stop in running { stop(CommandError.unavailable(dialog.blockingReason)) }
        return await withCheckedContinuation { continuation in
            agentDialogAnswer = continuation
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: AgentDialog.timeout)
                guard let self, self.agentDialogNumber == number else { return }
                self.answerAgentDialog(.dismiss)
            }
        }
    }

    /// Answers the dialog the page waits on. False when nothing waits.
    @discardableResult
    public func answerAgentDialog(_ answer: AgentDialogAnswer) -> Bool {
        guard let continuation = agentDialogAnswer else { return false }
        agentDialogAnswer = nil
        agentDialog = nil
        continuation.resume(returning: answer)
        return true
    }
}

/// A page's `alert`, `confirm` and `prompt`: shown to the person when the page is on screen,
/// held for the agent working in it otherwise (see `PageInterruptions.dialog`).
extension PageController {
    func pageAlert(_ message: String, from frame: WKFrameInfo) async {
        switch interruptions.dialog(isOnScreen: isOnScreen, agentIsWorking: runsWhileHidden) {
        case .refuse: return
        case .waitUntilShown: if await waitUntilShown() { await pageAlert(message, from: frame) }
        case .holdForAgent: _ = await waitForAgent(AgentDialog(kind: .alert, message: message, site: Self.dialogSite(frame)))
        case .show(let offersToBlock): _ = await presentDialog(dialog(message, from: frame, offersToBlock: offersToBlock))
        }
    }

    func pageConfirm(_ message: String, from frame: WKFrameInfo) async -> Bool {
        switch interruptions.dialog(isOnScreen: isOnScreen, agentIsWorking: runsWhileHidden) {
        case .refuse:
            return false
        case .waitUntilShown:
            return await waitUntilShown() ? await pageConfirm(message, from: frame) : false
        case .holdForAgent:
            return await waitForAgent(AgentDialog(kind: .confirm, message: message, site: Self.dialogSite(frame))).confirmed
        case .show(let offersToBlock):
            let alert = dialog(message, from: frame, offersToBlock: offersToBlock)
            alert.addButton(withTitle: String(localized: "OK"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            return await presentDialog(alert) == .alertFirstButtonReturn
        }
    }

    /// `prompt()`: the message with a text field filled with the page's default text. OK (Return)
    /// answers the text, Cancel (Esc) answers nil. Same rules as `alert` and `confirm`.
    func pagePrompt(_ prompt: String, defaultText: String?, from frame: WKFrameInfo) async -> String? {
        switch interruptions.dialog(isOnScreen: isOnScreen, agentIsWorking: runsWhileHidden) {
        case .refuse:
            return nil
        case .waitUntilShown:
            return await waitUntilShown() ? await pagePrompt(prompt, defaultText: defaultText, from: frame) : nil
        case .holdForAgent:
            let dialog = AgentDialog(kind: .prompt, message: prompt, site: Self.dialogSite(frame), defaultText: defaultText)
            return await waitForAgent(dialog).promptResult(for: dialog)
        case .show(let offersToBlock):
            let alert = dialog(prompt, from: frame, offersToBlock: offersToBlock)
            let field = NSTextField(string: String((defaultText ?? "").prefix(2_000)))
            field.frame = NSRect(x: 0, y: 0, width: 300, height: 22)
            field.cell?.wraps = false
            field.cell?.isScrollable = true
            alert.accessoryView = field
            alert.addButton(withTitle: String(localized: "OK"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            // Typing goes to the field at once, its text selected, as in other browsers. A sheet
            // focuses its default button when it starts, so the field takes focus right after.
            alert.layout()
            alert.window.initialFirstResponder = field
            Task { @MainActor in
                _ = alert.window.makeFirstResponder(field)
                field.selectText(nil)
            }
            return await presentDialog(alert) == .alertFirstButtonReturn ? field.stringValue : nil
        }
    }

    /// A page's `alert`, `confirm` or `prompt` for the person. Pages that aren't on screen never get
    /// here (they wait, see `waitUntilShown`), and from the second dialog on the person can block them.
    private func dialog(_ message: String, from frame: WKFrameInfo, offersToBlock: Bool) -> NSAlert {
        let alert = NSAlert()
        let host = frame.securityOrigin.host
        alert.messageText = host.isEmpty ? String(localized: "An embedded page") : AddressDisplay.asciiHost(host)
        alert.informativeText = String(message.prefix(2_000))
        if offersToBlock {
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = String(localized: "Don't show more dialogs from this page")
        }
        return alert
    }

    /// The site agents see, in ASCII like the person's dialog, so a lookalike host shows as one.
    private static func dialogSite(_ frame: WKFrameInfo) -> String? {
        let host = frame.securityOrigin.host
        return host.isEmpty ? nil : AddressDisplay.asciiHost(host)
    }

    private func presentDialog(_ alert: NSAlert) async -> NSApplication.ModalResponse {
        let response = await present(alert, in: webView)
        if alert.showsSuppressionButton, alert.suppressionButton?.state == .on { interruptions.blockDialogs() }
        return response
    }
}

/// A tab off screen doesn't get to interrupt you: its dialog waits, with a dot on the tab, until
/// you open the tab. The page waits with it, as it would for any dialog.
extension PageController {
    /// True once the page is on screen; false if the tab closed or went to sleep first.
    func waitUntilShown() async -> Bool {
        if isOnScreen { return true }
        let shown = await withCheckedContinuation { continuation in
            waitingDialogs.append(continuation)
            refreshState()
        }
        return shown && isOnScreen
    }

    /// The page's web view moved to a window: show what waited, if it's on screen now.
    func showWaitingDialogs() {
        guard isOnScreen, !waitingDialogs.isEmpty else { return }
        finishWaitingDialogs(shown: true)
    }

    /// Answers dialogs still waiting as dismissed (`confirm()` gets false), for a tab that closes or sleeps.
    public func dismissWaitingDialogs() {
        finishWaitingDialogs(shown: false)
    }

    private func finishWaitingDialogs(shown: Bool) {
        let waiting = waitingDialogs
        waitingDialogs = []
        refreshState()
        for dialog in waiting { dialog.resume(returning: shown) }
    }
}
