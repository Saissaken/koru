import AppKit
import BrowserCore
import FeatureKit
import SwiftUI

/// Hosts the feature card over the page. It covers the whole page so the card can grow and
/// animate freely, but only the card itself takes clicks: everything else goes to the page.
final class FeatureCardHostingView: NSHostingView<FeatureCardOverlay> {
    /// The card's frame in this view, reported by SwiftUI. Nil while no card shows.
    var cardFrame: CGRect?

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        // SwiftUI measures from the top left.
        let topLeft = CGPoint(x: local.x, y: isFlipped ? local.y : bounds.height - local.y)
        guard let cardFrame, cardFrame.contains(topLeft) else { return nil }
        return super.hitTest(point)
    }
}

/// The card of the current tab, in the page's top corner.
struct FeatureCardOverlay: View {
    let model: BrowserModel
    /// Tells the hosting view where the card is, so clicks elsewhere reach the page.
    let onFrame: (CGRect?) -> Void
    private static let space = "featureCardOverlay"

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                if let card = model.featureCard, card.tabID == nil || card.tabID == model.tabs.selectedID {
                    FeatureCardView(card: card, maxTextHeight: max(140, proxy.size.height - 230))
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { onFrame($0) }
                        .onDisappear { onFrame(nil) }
                        .transition(.cardBloom)
                        .id(card.id)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .coordinateSpace(.named(Self.space))
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: model.featureCard?.id)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: model.tabs.selectedID)
    }
}

/// A floating Liquid Glass card: a header, a status while it works, the text as it's written, and
/// a field for follow-ups. While the model works, the edge glows in Apple Intelligence's colors.
struct FeatureCardView: View {
    let card: FeatureCard
    let maxTextHeight: CGFloat
    @State private var draft = ""
    @State private var textHeight: CGFloat = 0
    @FocusState private var fieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let width: CGFloat = 404
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if card.phase == .preparing {
                CardStatus(text: card.status ?? String(localized: "Reading the page…"), progress: card.progress)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if !card.text.isEmpty {
                answer
                    .transition(.opacity)
            }
            if case .failed(let message) = card.phase {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .symbolRenderingMode(.multicolor)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            if let footnote = card.footnote, card.phase == .done {
                Text(footnote)
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
            if card.phase == .composing, card.text.isEmpty {
                starters
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if let prompt = card.inputPrompt, card.phase == .done || card.phase == .composing || isFailed {
                input(prompt)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(width: Self.width, alignment: .leading)
        .floatingGlass(in: shape)
        .overlay { IntelligenceGlow(shape: shape, isActive: card.phase.isRunning) }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.86), value: card.phase)
        .animation(.smooth(duration: 0.25), value: card.status)
        .animation(.smooth(duration: 0.25), value: card.text.isEmpty)
        .onExitCommand { card.onClose?() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(card.title)
        .task(id: card.phase) {
            guard card.phase == .composing else { return }
            // The field can only take focus once the card is in the window.
            try? await Task.sleep(for: .milliseconds(60))
            fieldFocused = true
        }
    }

    private var isFailed: Bool { if case .failed = card.phase { true } else { false } }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            CardGlyph(symbol: card.symbol, isActive: card.phase.isRunning, isDone: card.phase == .done)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                    .contentTransition(.opacity)
                HStack(spacing: 6) {
                    if !card.subtitle.isEmpty {
                        Text(card.subtitle).lineLimit(1).truncationMode(.middle)
                    }
                    if let badge = card.badge {
                        Label(badge, systemImage: "lock.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(.primary.opacity(0.07), in: Capsule())
                            .help(String(localized: "Runs on this Mac with Apple Intelligence. Nothing is sent anywhere."))
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                if card.phase.isRunning, let stop = card.onStop {
                    CardIconButton(symbol: "stop.fill", label: String(localized: "Stop"), action: stop)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                if card.phase == .done, !card.text.isEmpty, let copy = card.onCopy {
                    CopyButton(action: copy)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                CardIconButton(symbol: "xmark", label: String(localized: "Close")) { card.onClose?() }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    // MARK: Answer

    private var answer: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    StreamingText(text: card.text, arrivals: card.arrivals)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(max(textHeight, 1), maxTextHeight))
            .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: textHeight)
            .onChange(of: card.text) { _, _ in
                guard card.phase == .writing, textHeight > maxTextHeight else { return }
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }

    // MARK: Input

    private var starters: some View {
        let questions = [
            String(localized: "What is this page about?"),
            String(localized: "What are the key points?"),
            String(localized: "Explain it simply"),
        ]
        return FlowRow(spacing: 6) {
            ForEach(questions, id: \.self) { question in
                Button(question) { card.onSubmit?(question) }
                    .buttonStyle(StarterChipStyle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    private func input(_ prompt: String) -> some View {
        HStack(spacing: 8) {
            TextField(prompt, text: $draft)
                .textFieldStyle(.plain)
                .font(.body)
                .focused($fieldFocused)
                .onSubmit(submit)
            Button(action: submit) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 20))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(draft.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel(String(localized: "Ask"))
            .animation(.smooth(duration: 0.15), value: draft.isEmpty)
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(height: 34)
        .background(.primary.opacity(fieldFocused ? 0.08 : 0.05), in: Capsule())
        .overlay(Capsule().strokeBorder(.tint.opacity(fieldFocused ? 0.45 : 0), lineWidth: 1))
        .animation(.smooth(duration: 0.18), value: fieldFocused)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private func submit() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        draft = ""
        card.onSubmit?(question)
    }
}

// MARK: - Pieces

/// The card's symbol on a small disc in Apple Intelligence's colors. It breathes while working and
/// bounces once when the answer is done.
private struct CardGlyph: View {
    let symbol: String
    let isActive: Bool
    let isDone: Bool

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .symbolEffect(.pulse, options: .repeating, isActive: isActive)
            .symbolEffect(.bounce, value: isDone)
            .frame(width: 28, height: 28)
            .background(
                Circle().fill(AngularGradient(colors: IntelligencePalette.colors, center: .center, angle: .degrees(isActive ? 200 : 20)))
                    .saturation(isActive ? 1 : 0.85)
            )
            .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
            .shadow(color: IntelligencePalette.colors[1].opacity(isActive ? 0.45 : 0.15), radius: isActive ? 8 : 3)
            .animation(.easeInOut(duration: 1.2), value: isActive)
            .accessibilityHidden(true)
    }
}

/// "Reading part 2 of 5" with a light that sweeps across it, and a bar when there are steps.
private struct CardStatus: View {
    let text: String
    let progress: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                let period = 1.8
                let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                Text(text)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(LinearGradient(
                        stops: [
                            .init(color: .primary.opacity(0.4), location: 0),
                            .init(color: .primary.opacity(0.95), location: 0.5),
                            .init(color: .primary.opacity(0.4), location: 1),
                        ],
                        startPoint: UnitPoint(x: phase * 2.4 - 1.2, y: 0.5),
                        endPoint: UnitPoint(x: phase * 2.4 - 0.2, y: 0.5)
                    ))
                    .contentTransition(.opacity)
            }
            if let progress {
                GeometryReader { proxy in
                    Capsule().fill(.primary.opacity(0.08))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(LinearGradient(colors: IntelligencePalette.colors, startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(6, proxy.size.width * progress))
                        }
                }
                .frame(height: 4)
                .animation(.smooth(duration: 0.5), value: progress)
                .transition(.opacity)
                .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
            }
        }
    }
}

/// Apple Intelligence's colors, blue to violet to pink to orange and back to blue, so a turning
/// gradient has no seam.
enum IntelligencePalette {
    static let colors: [Color] = [
        Color(red: 0.03, green: 0.58, blue: 1.0),
        Color(red: 0.79, green: 0.35, blue: 0.87),
        Color(red: 1.0, green: 0.18, blue: 0.33),
        Color(red: 1.0, green: 0.56, blue: 0.02),
        Color(red: 0.03, green: 0.58, blue: 1.0),
    ]
}

/// The glowing edge while the model works: Apple Intelligence's colors turning slowly around the
/// card, a crisp line and a soft bloom. It fades out when the answer is done, and doesn't turn
/// with Reduce Motion. The timeline pauses when it isn't shown, so it costs nothing at rest.
struct IntelligenceGlow<S: InsettableShape>: View {
    let shape: S
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !isActive || reduceMotion)) { timeline in
            let degrees = reduceMotion ? 0 : (timeline.date.timeIntervalSinceReferenceDate * 70).truncatingRemainder(dividingBy: 360)
            let gradient = AngularGradient(colors: IntelligencePalette.colors, center: .center, angle: .degrees(degrees))
            ZStack {
                shape.strokeBorder(gradient, lineWidth: 9).blur(radius: 14).opacity(0.5)
                shape.strokeBorder(gradient, lineWidth: 1.6)
            }
        }
        .opacity(isActive ? 1 : 0)
        .animation(.easeOut(duration: isActive ? 0.35 : 0.9), value: isActive)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A round icon button that lights up under the pointer.
private struct CardIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(hovering ? .primary : .secondary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(.primary.opacity(hovering ? 0.1 : 0)))
                .contrastEdge(in: Circle(), strength: hovering ? .hover : .off)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Copy turns into a checkmark for a moment, so you see it worked.
private struct CopyButton: View {
    let action: () -> Void
    @State private var copied = false

    var body: some View {
        CardIconButton(symbol: copied ? "checkmark" : "doc.on.doc", label: String(localized: "Copy")) {
            action()
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                copied = false
            }
        }
        .contentTransition(.symbolEffect(.replace))
        .animation(.snappy(duration: 0.2), value: copied)
    }
}

private struct StarterChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        StarterChip(configuration: configuration)
    }

    private struct StarterChip: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.callout)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(.primary.opacity(hovering ? 0.1 : 0.06), in: Capsule())
                .contrastEdge(in: Capsule(), strength: hovering ? .hover : .off)
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .onHover { hovering = $0 }
                .animation(.snappy(duration: 0.15), value: hovering)
                .animation(.snappy(duration: 0.12), value: configuration.isPressed)
        }
    }
}

/// Lays out chips left to right, wrapping to a new line when one doesn't fit.
private struct FlowRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let last = rows.count - 1
            rows[last].width = rows[last].indices.isEmpty ? size.width : rows[last].width + spacing + size.width
            rows[last].height = max(rows[last].height, size.height)
            rows[last].indices.append(index)
        }
        return rows
    }
}

// MARK: - Transitions

private struct BloomModifier: ViewModifier {
    let progress: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(0.92 + 0.08 * progress, anchor: .topTrailing)
            .blur(radius: (1 - progress) * 10)
            .opacity(progress)
    }
}

extension AnyTransition {
    /// The card grows out of the corner, coming into focus as it does.
    static var cardBloom: AnyTransition {
        .modifier(active: BloomModifier(progress: 0), identity: BloomModifier(progress: 1))
    }
}
