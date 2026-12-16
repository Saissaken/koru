import Foundation
import Observation

/// A card that floats over the page with something a feature wrote for the user, such as an
/// on-device AI answer. The feature fills it in; the browser draws it in Liquid Glass and animates
/// it. Features never draw UI themselves.
@MainActor
@Observable
public final class FeatureCard: Identifiable {
    public enum Phase: Equatable, Sendable {
        /// Working before the first word: reading the page, the model getting ready.
        case preparing
        /// Words are arriving.
        case writing
        case done
        /// Waiting for the user to type, like a question.
        case composing
        case failed(String)

        public var isRunning: Bool { self == .preparing || self == .writing }
    }

    /// Where a stretch of `text` begins, and when it arrived, so new words can fade in.
    public struct Arrival: Equatable, Sendable {
        /// Counted in characters that draw: line breaks are left out, as they are when text is laid out.
        public var offset: Int
        public var date: Date
    }

    public nonisolated let id = UUID()
    /// The tab the card belongs to; it shows only while that tab is on screen.
    public var tabID: UUID?
    public var title: String
    /// One line under the title, like the site.
    public var subtitle: String
    /// An SF Symbol.
    public var symbol: String
    /// A small badge after the subtitle, like "On This Mac".
    public var badge: String?
    public var phase: Phase = .preparing
    /// What's happening while preparing, like "Reading part 2 of 5".
    public var status: String?
    /// From 0 to 1 when the work has steps.
    public var progress: Double?
    /// A note under the text, like "Summarized the first 12 parts of 30".
    public var footnote: String?
    /// The text so far. Change it with `setText(_:)` so new words fade in.
    public private(set) var text = ""
    public private(set) var arrivals: [Arrival] = []
    /// Placeholder of the field at the bottom, like "Ask a follow-up". Nil: no field.
    public var inputPrompt: String?
    /// Called with what the user typed in the field.
    @ObservationIgnored public var onSubmit: ((String) -> Void)?
    @ObservationIgnored public var onStop: (() -> Void)?
    @ObservationIgnored public var onCopy: (() -> Void)?
    @ObservationIgnored public var onClose: (() -> Void)?

    /// How long new words take to fade in. Arrivals well past it are dropped: they're fully shown.
    public nonisolated static let fadeDuration: TimeInterval = 0.45

    public init(title: String, subtitle: String = "", symbol: String, badge: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.badge = badge
    }

    /// Replaces the text. When the new text continues the old one, only the new part fades in.
    public func setText(_ new: String, at date: Date = Date()) {
        guard new != text else { return }
        if new.hasPrefix(text), !text.isEmpty {
            arrivals.removeAll { date.timeIntervalSince($0.date) > Self.fadeDuration + 0.3 }
            arrivals.append(Arrival(offset: text.reduce(into: 0) { if !$1.isNewline { $0 += 1 } }, date: date))
        } else {
            arrivals = [Arrival(offset: 0, date: date)]
        }
        text = new
        if phase == .preparing, !new.isEmpty { phase = .writing }
    }

    /// Starts over with empty text, for a new question in the same card.
    public func reset(title: String) {
        self.title = title
        text = ""
        arrivals = []
        status = nil
        progress = nil
        footnote = nil
        phase = .preparing
    }
}
