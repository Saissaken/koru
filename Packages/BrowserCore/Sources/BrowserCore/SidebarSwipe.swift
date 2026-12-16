import Foundation

/// A two-finger horizontal swipe on the sidebar, which moves to the profile beside the active one,
/// like Arc's spaces. The sidebar follows the fingers; letting go far or fast enough switches.
///
/// Pure math, so it's tested on Linux: the view feeds it trackpad deltas and draws `offset`.
public struct SidebarSwipe: Sendable, Equatable {
    public enum Axis: Sendable, Equatable { case undecided, horizontal, vertical }

    public enum Outcome: Sendable, Equatable {
        /// Go to the profile `step` places away: 1 next, -1 previous.
        case switchProfile(step: Int)
        /// Spring back.
        case cancel
    }

    /// How far the fingers travel before the swipe picks an axis.
    public static let decisionDistance = 6.0
    /// The share of the sidebar's width past which letting go switches.
    public static let commitFraction = 0.28
    /// A flick this fast (points a second) switches even when it moved less.
    public static let flickVelocity = 450.0
    /// A flick still has to move at least this far, so a twitch doesn't switch.
    public static let flickDistance = 24.0

    public let width: Double
    /// Whether there's a profile before (fingers moving right) and after (fingers moving left).
    public let hasPrevious: Bool
    public let hasNext: Bool

    public private(set) var axis: Axis = .undecided
    /// How far the fingers moved sideways; right is positive.
    public private(set) var travel = 0.0
    private var pendingX = 0.0
    private var pendingY = 0.0

    public init(width: Double, hasPrevious: Bool, hasNext: Bool) {
        self.width = max(width, 1)
        self.hasPrevious = hasPrevious
        self.hasNext = hasNext
    }

    /// Adds one trackpad event. `dx` and `dy` follow the fingers (right and down are positive).
    public mutating func move(dx: Double, dy: Double) {
        switch axis {
        case .horizontal:
            travel += dx
        case .vertical:
            return
        case .undecided:
            pendingX += dx
            pendingY += dy
            guard hypot(pendingX, pendingY) >= Self.decisionDistance else { return }
            // Sideways only when clearly sideways, so scrolling the tab list never switches by accident.
            if abs(pendingX) > abs(pendingY) * 1.5 {
                axis = .horizontal
                travel = pendingX
            } else {
                axis = .vertical
            }
        }
    }

    /// Where to draw the sidebar's content: with the fingers, and with rubber-band resistance
    /// toward an end that has no profile, so it still answers but clearly won't go.
    public var offset: Double {
        guard axis == .horizontal else { return 0 }
        let open = travel > 0 ? hasPrevious : hasNext
        if open { return min(max(travel, -width), width) }
        return Self.rubberBand(travel, limit: width)
    }

    /// The step a release now would take, for feedback before letting go (a haptic tap).
    public var armedStep: Int? { step(velocity: 0) }

    /// Letting go. `velocity` is the fingers' speed in points a second, right positive.
    public func end(velocity: Double) -> Outcome {
        step(velocity: velocity).map { .switchProfile(step: $0) } ?? .cancel
    }

    private func step(velocity: Double) -> Int? {
        guard axis == .horizontal, travel != 0 else { return nil }
        let step = travel > 0 ? -1 : 1
        guard step < 0 ? hasPrevious : hasNext else { return nil }
        let far = abs(travel) >= width * Self.commitFraction
        // A flick counts only in the direction it's moving.
        let flick = abs(travel) >= Self.flickDistance && abs(velocity) >= Self.flickVelocity
            && (velocity > 0) == (travel > 0)
        return far || flick ? step : nil
    }

    /// iOS-style resistance: moves less the further it goes, never past `limit`.
    public static func rubberBand(_ distance: Double, limit: Double, coefficient: Double = 0.55) -> Double {
        let magnitude = abs(distance)
        let damped = (1 - 1 / (magnitude * coefficient / limit + 1)) * limit
        return distance < 0 ? -damped : damped
    }
}
