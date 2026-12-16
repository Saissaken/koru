import AppKit
import BrowserCore
import Foundation

/// "Send Feedback": bugs become GitHub issues, ideas and the rest GitHub discussions.
/// No server: Koru opens the page filled in, and the person posts it there.
extension BrowserModel {
    /// Only versions. Never the page, the profile or anything about the person.
    var feedbackEnvironment: FeedbackEnvironment {
        FeedbackEnvironment(
            appVersion: BrowserApplication.version,
            channel: BrowserApplication.channel,
            macOS: ProcessInfo.processInfo.operatingSystemVersion
        )
    }

    func feedbackKind(_ invocation: CommandInvocation) throws -> FeedbackKind {
        guard let raw = invocation.string("kind"), !raw.isEmpty else { return .bug }
        guard let kind = FeedbackKind(rawValue: raw.lowercased()) else { throw CommandError.invalidValue("kind", raw) }
        return kind
    }

    /// The feedback an invocation carries, or nil when it has no text and the form should show.
    func feedback(from invocation: CommandInvocation) throws -> Feedback? {
        let kind = try feedbackKind(invocation)
        guard let text = invocation.string("text"), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return Feedback(kind: kind, title: invocation.string("title") ?? "", details: text, environment: feedbackEnvironment)
    }

    /// Opens the filled-in GitHub page in a new tab. A screenshot goes on the clipboard,
    /// because an address can't carry a picture: the page asks to paste it with ⌘V.
    func send(_ feedback: Feedback, screenshot: Data? = nil) {
        if let screenshot { Self.copyImage(screenshot) }
        openInNewTab(feedback.url)
    }

    private static func copyImage(_ data: Data) {
        guard let image = NSBitmapImageRep(data: data), let png = image.representation(using: .png, properties: [:]) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)
    }
}
