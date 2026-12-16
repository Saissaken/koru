import BrowserCore
import SwiftUI

// What the command bar shows while it does what a sentence asks: the model thinking, a preview
// of the commands to confirm with Return, or why it couldn't. See CommandAssistant.

/// Replaces the result list while the assistant is busy or waiting for Return.
struct CommandBarAskPanel: View {
    let model: BrowserModel

    var body: some View {
        Group {
            switch model.assistant.phase {
            case .idle:
                EmptyView()
            case .thinking(let request):
                AskThinkingRow(request: request)
                    .transition(.opacity)
            case .preview(let plan):
                AskPreview(plan: plan, reopenKeys: reopenKeys)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            case .failed(_, let message):
                AskFailure(message: message)
                    .transition(.opacity.combined(with: .offset(y: -4)))
            }
        }
        .padding(8)
    }

    private var reopenKeys: String? {
        model.shortcuts.chords(for: CommandInvocation(.tabsReopen)).first?.symbols
    }
}

/// The request, and "Thinking…" with light moving across it.
private struct AskThinkingRow: View {
    let request: String

    var body: some View {
        HStack(spacing: 10) {
            SparkleIcon(isAnimating: true)
            VStack(alignment: .leading, spacing: 1) {
                Text("“\(request)”").lineLimit(1)
                ShimmerText(String(localized: "Thinking…"))
                    .font(.system(size: 11))
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 14))
        .padding(.horizontal, 10)
        .frame(height: 42)
        .accessibilityElement(children: .combine)
    }
}

/// What will happen, and the keys to run it or go back.
private struct AskPreview: View {
    let plan: CommandPlan
    let reopenKeys: String?
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let maxRows = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                SparkleIcon(isAnimating: false)
                Text(headline).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)

            VStack(spacing: 2) {
                ForEach(Array(plan.steps.prefix(Self.maxRows).enumerated()), id: \.element.id) { index, step in
                    AskStepRow(step: step)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared || reduceMotion ? 0 : 6)
                        .animation(reduceMotion ? .easeOut(duration: 0.15)
                                   : .spring(response: 0.36, dampingFraction: 0.84).delay(Double(index) * 0.035), value: appeared)
                }
                if plan.steps.count > Self.maxRows {
                    Text("and \(plan.steps.count - Self.maxRows) more")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 40)
                        .padding(.vertical, 4)
                }
            }

            HStack(spacing: 12) {
                if let note { Text(note).font(.system(size: 11)).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                KeyHint(key: "esc", label: String(localized: "Back"))
                KeyHint(key: "↩", label: String(localized: "Run"), isProminent: true)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 2)
        }
        .onAppear { appeared = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(headline)
    }

    private var headline: String {
        if let count = plan.closedTabCount {
            return count == 1 ? String(localized: "Close 1 Tab") : String(localized: "Close \(count) Tabs")
        }
        if !plan.summary.isEmpty { return plan.summary }
        return String(localized: "Run \(plan.steps.count) Commands")
    }

    /// How to undo it, or that it can't be undone.
    private var note: String? {
        if plan.closedTabCount != nil { return reopenKeys.map { String(localized: "\($0) reopens closed tabs") } }
        return plan.steps.contains { $0.descriptor.isDestructive } ? String(localized: "This can't be undone.") : nil
    }
}

private struct AskStepRow: View {
    let step: CommandPlan.Step

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let tab = step.tab {
                    FaviconView(url: tab.url, size: 16)
                } else {
                    Image(systemName: step.descriptor.symbol).font(.system(size: 13)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 20)
            Text(title).lineLimit(1)
            Spacer(minLength: 8)
            if step.tab != nil {
                Text(String(localized: String.LocalizationValue(step.descriptor.title)))
                    .font(.system(size: 11))
                    .foregroundStyle(step.descriptor.isDestructive ? AnyShapeStyle(.red.opacity(0.85)) : AnyShapeStyle(.secondary))
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).fill(.primary.opacity(0.04)))
    }

    private var title: String {
        if let tab = step.tab { return tab.displayTitle.isEmpty ? (tab.url?.absoluteString ?? "") : tab.displayTitle }
        return String(localized: String.LocalizationValue(step.descriptor.title))
    }
}

private struct AskFailure: View {
    let message: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.bubble")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 20)
            Text(message).lineLimit(2)
            Spacer(minLength: 8)
            KeyHint(key: "esc", label: String(localized: "Back"))
        }
        .font(.system(size: 13))
        .padding(.horizontal, 10)
        .frame(minHeight: 42)
    }
}

/// A key and what it does, like "↩ Run".
private struct KeyHint: View {
    let key: String
    let label: String
    var isProminent = false

    var body: some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.primary.opacity(isProminent ? 0.14 : 0.07)))
            Text(label).font(.system(size: 11, weight: isProminent ? .semibold : .regular))
        }
        .foregroundStyle(isProminent ? .primary : .secondary)
    }
}

// MARK: - The Apple Intelligence look

/// The colors of Apple Intelligence's glow.
enum IntelligenceColors {
    static let all: [Color] = [
        Color(red: 1.0, green: 0.62, blue: 0.24), Color(red: 0.98, green: 0.36, blue: 0.55),
        Color(red: 0.69, green: 0.38, blue: 0.98), Color(red: 0.29, green: 0.56, blue: 1.0),
        Color(red: 0.32, green: 0.84, blue: 0.96), Color(red: 1.0, green: 0.62, blue: 0.24),
    ]
}

/// Sparkles in the Apple Intelligence colors. Pulses gently while the model thinks.
struct SparkleIcon: View {
    var isAnimating: Bool
    var size: CGFloat = 13
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(LinearGradient(colors: IntelligenceColors.all, startPoint: .topLeading, endPoint: .bottomTrailing))
            .symbolEffect(.pulse, options: .repeating, isActive: isAnimating && !reduceMotion)
            .frame(width: 20)
            .accessibilityHidden(true)
    }
}

/// Text with a soft band of light sweeping across it, for "Thinking…". Still with Reduce Motion.
private struct ShimmerText: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String) { self.text = text }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion)) { context in
            let period = 1.4
            let x = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period * 1.6 - 0.3
            Text(text).foregroundStyle(LinearGradient(stops: [
                .init(color: .secondary, location: 0),
                .init(color: .secondary, location: min(max(x - 0.18, 0), 1)),
                .init(color: .primary, location: min(max(x, 0), 1)),
                .init(color: .secondary, location: min(max(x + 0.18, 0), 1)),
                .init(color: .secondary, location: 1),
            ], startPoint: .leading, endPoint: .trailing))
        }
    }
}

/// A slowly turning ring of Apple Intelligence colors around the command bar while the model thinks.
struct IntelligenceGlow<S: InsettableShape>: View {
    let shape: S
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isActive {
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion)) { context in
                    let angle = Angle.degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4 * 360)
                    let gradient = AngularGradient(colors: IntelligenceColors.all, center: .center, angle: reduceMotion ? .zero : angle)
                    ZStack {
                        shape.strokeBorder(gradient, lineWidth: 6).blur(radius: 10).opacity(0.55)
                        shape.strokeBorder(gradient, lineWidth: 1.5)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: isActive)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension CommandSuggestion {
    var isAsk: Bool {
        if case .ask = self { return true }
        return false
    }
}
