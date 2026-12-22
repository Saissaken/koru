import AppKit
import BrowserCore
import SwiftUI

/// The words of a site's question, like Safari's.
@MainActor
enum PermissionPrompt {
    struct Answer {
        var allow: Bool
        var remember: Bool
    }

    /// Allow can't be pressed until the question has been on screen this long: a page can ask at
    /// any moment while you click or type in it, and that click or Return must not allow.
    static let inputDelay = Duration.milliseconds(800)

    static func message(for request: PermissionRequest) -> String {
        let site = request.site
        let set = Set(request.permissions)
        if set == [.camera, .microphone] { return String(localized: "Allow “\(site)” to use your camera and microphone?") }
        switch request.permissions.first {
        case .camera: return String(localized: "Allow “\(site)” to use your camera?")
        case .microphone: return String(localized: "Allow “\(site)” to use your microphone?")
        case .location: return String(localized: "Allow “\(site)” to use your current location?")
        case .notifications: return String(localized: "Allow “\(site)” to send you notifications?")
        // Never prompted by Koru: screen sharing shows the macOS picker; pop-ups, autoplay, JavaScript and clean links follow the site's rule.
        case .screenSharing, .popups, .autoplay, .javascript, .cleanLinks, nil: return String(localized: "Allow “\(site)”?")
        }
    }

    static func detail(for request: PermissionRequest) -> String {
        request.isFromThirdPartyFrame
            ? String(localized: "The request comes from content embedded in this page. You can change this later in Settings › Websites.")
            : String(localized: "You can change this later in Settings › Websites or from the site's info.")
    }
}

/// The question in the popover: Esc and Return both answer Don't Allow, so a key meant for the
/// page can never allow. Allowing takes a click (or VoiceOver / Full Keyboard Access on the button).
struct PermissionPromptView: View {
    let request: PermissionRequest
    let onAnswer: (PermissionPrompt.Answer) -> Void
    @State private var remember = true
    @State private var armed = false
    /// Answered once: a double click or a second Return can't answer the next question.
    @State private var answered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                if let symbol = request.permissions.first?.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(PermissionPrompt.message(for: request)).font(.headline)
                    Text(PermissionPrompt.detail(for: request)).font(.callout).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Toggle("Remember for this website", isOn: $remember).toggleStyle(.checkbox)
            HStack {
                Spacer()
                Button("Don't Allow") { answer(allow: false) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(answered)
                Button("Allow") { answer(allow: true) }
                    .disabled(!armed || answered)
            }
        }
        .onExitCommand { answer(allow: false) }
        .padding(16)
        .frame(width: 320)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(PermissionPrompt.message(for: request)))
        .task {
            try? await Task.sleep(for: PermissionPrompt.inputDelay)
            armed = true
        }
    }

    private func answer(allow: Bool) {
        guard !answered else { return }
        answered = true
        onAnswer(.init(allow: allow, remember: remember))
    }
}

/// Shows the question of the tab on screen in a popover by the address, or at the top of the page
/// when the sidebar is hidden. Not modal: only the asking tab waits. Another tab on screen hides
/// the question; coming back shows it again. One per window.
@MainActor
final class PermissionPopover: NSObject, NSPopoverDelegate {
    struct Anchor {
        let view: NSView
        let rect: NSRect
        let edge: NSRectEdge
    }

    private let model: BrowserModel
    private var popover: NSPopover?
    private var shownEntry: UUID?
    private weak var shownAnchor: NSView?

    init(model: BrowserModel) {
        self.model = model
    }

    /// Shows `entry`'s question by `anchor`, or closes the popover when there's none.
    func show(_ entry: QuietPermissionQueue.Entry?, at anchor: Anchor) {
        guard let entry, anchor.view.window != nil else { return close() }
        if entry.id == shownEntry, anchor.view === shownAnchor, popover?.isShown == true { return }
        close()
        let popover = NSPopover()
        popover.behavior = .applicationDefined
        popover.animates = !Motion.reducesMotion
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: PermissionPromptView(request: entry.request) { [weak self] answer in
            self?.model.perform(CommandInvocation(.permissionsAnswerRequest, [
                "allow": .boolean(answer.allow), "remember": .boolean(answer.remember),
            ]))
        })
        popover.show(relativeTo: anchor.rect, of: anchor.view, preferredEdge: anchor.edge)
        self.popover = popover
        shownEntry = entry.id
        shownAnchor = anchor.view
        // Esc and Return answer it, and VoiceOver reads it, without a click.
        if let content = popover.contentViewController?.view {
            content.window?.makeKey()
            NSAccessibility.post(element: content, notification: .layoutChanged, userInfo: [.uiElements: [content]])
        }
    }

    func close() {
        popover?.close()
        popover = nil
        shownEntry = nil
        shownAnchor = nil
    }

    /// Only an answer, another tab or a hidden sidebar closes it: not a click on the page.
    func popoverShouldClose(_ popover: NSPopover) -> Bool { false }
}

/// An empty view a popover points at. Never takes clicks.
class PopoverAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
