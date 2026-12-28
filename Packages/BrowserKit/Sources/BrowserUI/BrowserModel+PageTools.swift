import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Agents' hands on a page: find, click, type, press keys, scroll, wait and look. They work in the tab's own
/// web view, in the background, so the user's selection and focus never move. They reach into
/// the page's frames and open shadow roots; see `PageController.perform(_:)`.
extension BrowserModel {
    /// `byAgent`: an agent asked, so sending a payment or sign-in form waits for the person's yes.
    func runPageTool(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession? = nil, byAgent: Bool = false) async throws -> CommandResult {
        let page = (session ?? self.session).page(for: id)
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        // Waiting has its own clock, and words can show while the page still loads.
        if let wait = try PageWait(invocation) {
            let details = try await page.wait(for: wait)
            return try .json(JSONValue.object(describe(page, id, details)))
        }
        try await waitWhileLoading(page)

        if invocation.id == .pageScreenshot {
            let shot = try await page.screenshotJPEG()
            let state = page.state
            var result = try CommandResult.json(PageShot(id: id, title: state.title, url: state.url, width: shot.width, height: shot.height))
            result.images = [CommandImage(data: shot.data, mimeType: "image/jpeg")]
            return result
        }

        guard let action = try PageAction(invocation) else {
            throw CommandError.unavailable("\(invocation.id) isn't a page tool.")
        }
        if byAgent, let form = await page.sensitiveForm(sentBy: action) {
            try await askBeforeAgentSends(form)
        }
        let before = page.state.url
        let dialogWaited = page.agentDialog != nil
        var details: [String: JSONValue]
        do {
            details = try await page.perform(action)
        } catch where !dialogWaited && page.agentDialog != nil {
            // The action opened a dialog, which stopped the page before it could answer. It
            // happened; the answer says what waits (`describe` adds `dialog`).
            details = ["note": .string("The page opened a dialog and waits for it: answer with page.dialog.")]
        }

        if action.mayNavigate {
            // Give a click or a submit a moment to start loading, then let it finish.
            try await Task.sleep(for: .milliseconds(300))
            try await waitWhileLoading(page)
        }
        details = describe(page, id, details)
        if action.mayNavigate { details["navigated"] = .bool(page.state.url != before) }
        return try .json(JSONValue.object(details))
    }

    /// Asks the person whether an agent may send a payment or sign-in form (security audit AGT-3),
    /// and throws unless they say yes. One question at a time and none for a minute after a no (AGT4-1).
    private func askBeforeAgentSends(_ form: SensitiveForm) async throws {
        if let refusal = agents.formQuestions.refusal() { throw CommandError.unavailable(refusal) }
        agents.formQuestions.begin()
        let allowed = await allowsAgentToSend(form)
        agents.formQuestions.end(allowed: allowed)
        guard allowed else { throw CommandError.unavailable(form.refusal) }
    }

    /// The question. Koru comes to the front for it, maybe while the person types in another app,
    /// so Return answers Don’t Send: only a click on Send sends (AGT4-1). A sheet on the
    /// window, so the rest of the app keeps working; app-modal only with no window open.
    private func allowsAgentToSend(_ form: SensitiveForm) async -> Bool {
        let site = form.site.isEmpty ? String(localized: "this page") : form.site
        let alert = NSAlert()
        alert.alertStyle = .warning
        switch form.kind {
        case .payment:
            alert.messageText = String(localized: "Let the agent send a payment form on \(site)?")
            alert.informativeText = String(localized: "An agent is about to send card details or pay on this site. Only allow it if you asked the agent to buy this.")
        case .signIn:
            alert.messageText = String(localized: "Let the agent sign in on \(site)?")
            alert.informativeText = String(localized: "An agent is about to send a password or a sign-in code on this site. Only allow it if you asked the agent to sign in here.")
        }
        let send = alert.addButton(withTitle: String(localized: "Send"))
        let dontSend = alert.addButton(withTitle: String(localized: "Don’t Send"))
        send.keyEquivalent = ""
        dontSend.keyEquivalent = "\r"
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            await alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
        return response == .alertFirstButtonReturn
    }

    /// An action's details with the tab it happened in and where that tab is now. The title and
    /// the elements' names are the website's: `untrusted` says so.
    private func describe(_ page: PageController, _ id: Tab.ID, _ details: [String: JSONValue]) -> [String: JSONValue] {
        var details = details
        let state = page.state
        details["untrusted"] = .bool(true)
        details["tab"] = .string(id.uuidString)
        details["title"] = .string(state.title)
        details["url"] = state.url.map { JSONValue.string($0.absoluteString) } ?? JSONValue.null
        details["isLoading"] = .bool(state.isLoading)
        if let dialog = page.agentDialog { details["dialog"] = dialog.json }
        return details
    }

    /// `page.dialog`: what the tab's page waits for, as JSON, or the agent's answer to it.
    func runPageDialog(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession? = nil) throws -> CommandResult {
        let session = session ?? self.session
        let answer = try AgentDialogAnswer(invocation)
        // A sleeping tab waits for nothing; don't wake it to say so.
        let page = session.isAwake(id) ? session.page(for: id) : nil
        guard let answer else { return try .json(PageDialogReport(tab: id, dialog: page?.agentDialog?.json ?? .null)) }
        guard let page, let dialog = page.agentDialog else { throw CommandError.unavailable("The page doesn't wait for a dialog.") }
        page.answerAgentDialog(answer)
        let said = answer.confirmed ? "accept" : "dismiss"
        return try .json(PageDialogReport(tab: id, dialog: .null, answered: "\(dialog.kind.rawValue): \(said)"))
    }

    /// Waits up to ten seconds for a page that is still loading.
    func waitWhileLoading(_ page: PageController) async throws {
        for _ in 0..<50 where page.state.isLoading || page.state.url == nil {
            try await Task.sleep(for: .milliseconds(200))
        }
    }
}

struct PageShot: Encodable {
    var id: UUID
    var title: String
    var url: URL?
    var width: Int
    var height: Int
}

/// `page.dialog`'s answer.
struct PageDialogReport: Encodable {
    var tab: UUID
    /// What waits, or null.
    var dialog: JSONValue
    var answered: String?
}
