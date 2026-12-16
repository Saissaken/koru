import FeatureKit
import SwiftUI

/// Text that's being written: each new stretch fades in, rising slightly out of a blur, instead of
/// popping in. Animates only while something is fading, then stops drawing frames.
struct StreamingText: View {
    let text: String
    let arrivals: [FeatureCard.Arrival]
    /// True once the newest words have fully faded in, so the timeline can pause.
    @State private var settled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: settled || reduceMotion)) { timeline in
            Text(text)
                .font(.system(size: 13))
                .lineSpacing(3.5)
                .textSelection(.enabled)
                .textRenderer(FadeInRenderer(arrivals: reduceMotion ? [] : arrivals, now: timeline.date))
        }
        .task(id: arrivals.last?.date) {
            guard arrivals.last != nil, !reduceMotion else { return }
            settled = false
            try? await Task.sleep(for: .seconds(FadeInRenderer.longest + 0.05))
            if !Task.isCancelled { settled = true }
        }
        .accessibilityLabel(text)
    }
}

/// Draws glyphs that arrived less than `FeatureCard.fadeDuration` ago partly faded, blurred and lowered.
private struct FadeInRenderer: TextRenderer {
    /// Each glyph of a stretch starts a little after the one before, so words sweep in left to right.
    static let stagger: TimeInterval = 0.012
    static let maxStagger: TimeInterval = 0.2
    static var longest: TimeInterval { FeatureCard.fadeDuration + maxStagger }

    var arrivals: [FeatureCard.Arrival]
    var now: Date

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let fresh = arrivals.filter { now.timeIntervalSince($0.date) < Self.longest }
        guard let first = fresh.first else {
            for line in layout { context.draw(line) }
            return
        }
        var index = 0
        for line in layout {
            for run in line {
                let end = index + run.count
                // Runs that are fully older than the newest words draw as they are, in one go.
                if end <= first.offset {
                    context.draw(run)
                    index = end
                    continue
                }
                for slice in run {
                    let progress = self.progress(ofGlyph: index, in: fresh)
                    index += 1
                    if progress >= 1 {
                        context.draw(slice)
                        continue
                    }
                    var glyph = context
                    glyph.opacity = progress
                    glyph.translateBy(x: 0, y: (1 - progress) * 3)
                    if progress < 0.9 { glyph.addFilter(.blur(radius: (1 - progress) * 2.5)) }
                    glyph.draw(slice)
                }
            }
        }
    }

    /// From 0 (just arrived) to 1 (fully shown), eased out.
    private func progress(ofGlyph index: Int, in fresh: [FeatureCard.Arrival]) -> Double {
        guard let arrival = fresh.last(where: { $0.offset <= index }) else { return 1 }
        let delay = min(Double(index - arrival.offset) * Self.stagger, Self.maxStagger)
        let linear = min(max((now.timeIntervalSince(arrival.date) - delay) / FeatureCard.fadeDuration, 0), 1)
        return 1 - pow(1 - linear, 3)
    }
}
