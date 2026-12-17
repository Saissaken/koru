import AppKit
import SwiftUI

/// Koru's motion, in one place, so every animation feels like the same app.
///
/// Springs, not curves: they start at the speed of the gesture and settle without a hard stop.
/// Each one is short (0.2–0.3 s) and barely bounces. With Reduce Motion on, nothing slides or
/// grows: things fade in place, as Apple's apps do.
enum Motion {
    /// Hover, selection and small state changes.
    static let quick = Animation.spring(duration: 0.2, bounce: 0.1)
    /// Rows and cards appearing, moving or going away.
    static let standard = Animation.spring(duration: 0.26, bounce: 0.12)
    /// Panels that open over the page, like the command bar.
    static let panel = Animation.spring(duration: 0.3, bounce: 0.16)
    /// What replaces movement when Reduce Motion is on.
    static let fade = Animation.easeInOut(duration: 0.15)

    static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// `animation`, or a plain fade with Reduce Motion on.
    static func resolved(_ animation: Animation) -> Animation { reducesMotion ? fade : animation }

    /// The duration AppKit animations use for the same moves: the sidebar sliding in and out.
    static var appKitDuration: TimeInterval { reducesMotion ? 0 : 0.22 }

    /// `quick`'s length for AppKit moves, like a split's divider moved from the keyboard. Nothing
    /// moves with Reduce Motion: it's 0.
    static var appKitQuickDuration: TimeInterval { reducesMotion ? 0 : 0.2 }

    /// `fade`'s length for AppKit: things that only appear or disappear, with or without Reduce Motion.
    static let appKitFadeDuration: TimeInterval = 0.15
}

extension AnyTransition {
    /// A row coming in or out of a list: it grows from its own top edge and fades.
    static var row: AnyTransition {
        Motion.reducesMotion ? .opacity
            : .asymmetric(insertion: .scale(scale: 0.94, anchor: .top).combined(with: .opacity),
                          removal: .scale(scale: 0.96).combined(with: .opacity))
    }

    /// A tile or icon coming or going: it grows from its center and fades.
    static var tile: AnyTransition {
        Motion.reducesMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity)
    }

    /// A floating card at the top of the page or the bottom of the sidebar: it drops in from `edge`.
    static func card(from edge: Edge) -> AnyTransition {
        Motion.reducesMotion ? .opacity
            : .move(edge: edge).combined(with: .scale(scale: 0.96, anchor: edge == .top ? .top : .bottom)).combined(with: .opacity)
    }
}

extension View {
    /// `.animation(_:value:)` with Koru's motion, a fade when Reduce Motion is on.
    func motion<V: Equatable>(_ animation: Animation = Motion.standard, value: V) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    let animation: Animation
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? Motion.fade : animation, value: value)
    }
}
