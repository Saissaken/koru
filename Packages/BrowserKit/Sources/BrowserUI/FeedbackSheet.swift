import AppKit
import BrowserCore
import SwiftUI

/// What the feedback sheet is filling in.
@MainActor @Observable
final class FeedbackForm {
    var kind: FeedbackKind
    var title = ""
    var details = ""
    var attachesScreenshot = false
    /// A JPEG of the page in front, taken when the sheet opens. Nil until it's ready, or with no page.
    var screenshot: Data?
    var preview: NSImage?
    let environment: FeedbackEnvironment

    init(kind: FeedbackKind, environment: FeedbackEnvironment) {
        self.kind = kind
        self.environment = environment
    }

    var feedback: Feedback {
        Feedback(kind: kind, title: title, details: details, hasScreenshot: attachedScreenshot != nil, environment: environment)
    }

    var attachedScreenshot: Data? { attachesScreenshot ? screenshot : nil }
}

/// ⌘T "Send Feedback": a small native sheet. Pick Bug, Idea or Other, write, maybe add a
/// screenshot of the page, then finish on GitHub, where you see exactly what gets posted.
struct FeedbackSheet: View {
    @Bindable var form: FeedbackForm
    let onCancel: () -> Void
    let onSend: () -> Void

    private enum Field { case title, details }
    @FocusState private var focus: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Picker("Kind", selection: $form.kind) {
                ForEach(FeedbackKind.allCases, id: \.self) { kind in
                    Label(Self.name(kind), systemImage: Self.symbol(kind)).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 8) {
                TextField(Self.titlePrompt(form.kind), text: $form.title)
                    .textFieldStyle(.roundedBorder)
                    .focused($focus, equals: .title)
                details
            }

            screenshotRow

            Text("Koru adds only \(form.environment.appDescription) and \(form.environment.macOSDescription). You see everything on GitHub before it's posted.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(action: onSend) {
                    Label("Continue on GitHub", systemImage: "arrow.up.forward")
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(form.feedback.isEmpty)
                .help("⌘↩")
            }
        }
        .padding(20)
        .frame(width: 480)
        .animation(.snappy(duration: 0.2), value: form.kind)
        .animation(.snappy(duration: 0.2), value: form.attachesScreenshot)
        .onAppear { focus = .details }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: Self.symbol(form.kind))
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                // A quarter of its size, like the Settings pane icons.
                .background(RoundedRectangle(cornerRadius: 36 * 0.25, style: .continuous).fill(Self.color(form.kind).gradient))
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                Text("Send Feedback").font(.headline)
                Text(Self.subtitle(form.kind))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var details: some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
        return ZStack(alignment: .topLeading) {
            TextEditor(text: $form.details)
                .font(.body)
                .scrollContentBackground(.hidden)
                .focused($focus, equals: .details)
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
            if form.details.isEmpty {
                Text(Self.detailsPrompt(form.kind))
                    .font(.body)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 150)
        .background(Color(nsColor: .textBackgroundColor), in: shape)
        .overlay(shape.strokeBorder(.separator))
    }

    private var screenshotRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $form.attachesScreenshot) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Attach a screenshot of this page")
                    Text("Koru copies it. On GitHub, paste it with ⌘V.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(form.screenshot == nil)

            if form.attachesScreenshot, let preview = form.preview {
                Image(nsImage: preview)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 120)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).strokeBorder(.separator))
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }

    // MARK: Words and looks for each kind

    static func name(_ kind: FeedbackKind) -> String {
        switch kind {
        case .bug: String(localized: "Bug")
        case .idea: String(localized: "Idea")
        case .other: String(localized: "Other")
        }
    }

    static func symbol(_ kind: FeedbackKind) -> String {
        switch kind {
        case .bug: "ladybug.fill"
        case .idea: "lightbulb.fill"
        case .other: "bubble.left.fill"
        }
    }

    static func color(_ kind: FeedbackKind) -> Color {
        switch kind {
        case .bug: .red
        case .idea: .yellow
        case .other: .blue
        }
    }

    static func subtitle(_ kind: FeedbackKind) -> String {
        switch kind {
        case .bug: String(localized: "Something isn't working? It becomes an issue on GitHub.")
        case .idea: String(localized: "Ideas go to GitHub Discussions, where others can vote on them.")
        case .other: String(localized: "Questions, thanks or anything else, in GitHub Discussions.")
        }
    }

    static func titlePrompt(_ kind: FeedbackKind) -> String {
        switch kind {
        case .bug: String(localized: "Short summary, like “Videos stutter on YouTube”")
        case .idea: String(localized: "Your idea in a few words")
        case .other: String(localized: "Subject")
        }
    }

    static func detailsPrompt(_ kind: FeedbackKind) -> String {
        switch kind {
        case .bug: String(localized: "What happened, and what did you expect? Steps to make it happen again help a lot.")
        case .idea: String(localized: "What would you like Koru to do, and why?")
        case .other: String(localized: "Write anything.")
        }
    }
}

extension BrowserWindowController {
    /// Shows the feedback sheet on this window, with a screenshot of the page ready to attach.
    func showFeedbackSheet(kind: FeedbackKind) {
        guard let window, window.attachedSheet == nil else {
            window?.attachedSheet?.makeKeyAndOrderFront(nil)
            return
        }
        let model = model
        let form = FeedbackForm(kind: kind, environment: model.feedbackEnvironment)
        let close = { [weak window] in
            guard let window, let sheet = window.attachedSheet else { return }
            window.endSheet(sheet)
        }
        let view = FeedbackSheet(form: form, onCancel: close, onSend: {
            let feedback = form.feedback
            guard !feedback.isEmpty else { return }
            let screenshot = form.attachedScreenshot
            close()
            model.send(feedback, screenshot: screenshot)
        })
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        window.beginSheet(NSWindow(contentViewController: host))

        guard let page = model.selectedPage else { return }
        Task { [weak form] in
            guard let shot = try? await page.screenshotJPEG(maxWidth: 1600, quality: 0.85) else { return }
            form?.screenshot = shot.data
            form?.preview = NSImage(data: shot.data)
        }
    }
}
