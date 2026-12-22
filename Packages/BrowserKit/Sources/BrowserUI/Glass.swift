import AppKit
import SwiftUI

/// Liquid Glass where the system has it (macOS 26 and later), the closest material before that.
/// Use it for floating surfaces: the command bar, cards and popovers. Controls get glass by themselves.
extension View {
    @ViewBuilder
    func floatingGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            materialSurface(in: shape)
        }
        #else
        materialSurface(in: shape)
        #endif
    }

    private func materialSurface<S: Shape>(in shape: S) -> some View {
        background(.regularMaterial, in: shape)
            .overlay(shape.stroke(.primary.opacity(0.08), lineWidth: 1))
            .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
    }
}

/// Corner radii that follow the system's: rounder from macOS 26 on, as windows and controls are.
enum CornerRadius {
    static var floatingPanel: CGFloat { isGlassAvailable ? 22 : 14 }
    static var card: CGFloat { isGlassAvailable ? 18 : 12 }
    static var row: CGFloat { isGlassAvailable ? 10 : 8 }
    static var tile: CGFloat { isGlassAvailable ? 12 : 10 }
    /// Key caps, small badges and drop targets inside a row.
    static var small: CGFloat { isGlassAvailable ? 6 : 5 }
    /// The page card. The same on every macOS for now, so split views and the loading bar keep their shape.
    static let page: CGFloat = 10

    static var isGlassAvailable: Bool {
        if #available(macOS 26.0, *) { true } else { false }
    }
}

extension View {
    /// Glass for small controls in the sidebar: the address pill, favorite tiles, the active profile.
    /// Interactive glass reacts to the pointer and to clicks. Before macOS 26, `fallback` fills the shape.
    @ViewBuilder
    func controlGlass<S: Shape>(in shape: S, tint: Color? = nil, fallback: some ShapeStyle) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            glassEffect(Glass.regular.tint(tint).interactive(), in: shape)
        } else {
            background(fallback, in: shape)
        }
        #else
        background(fallback, in: shape)
        #endif
    }
}

extension View {
    /// Groups nearby glass so it samples the background once and blends as one surface, as
    /// DESIGN.md asks: favorite tiles, the controls at the bottom of the sidebar.
    @ViewBuilder
    func glassContainer(spacing: CGFloat) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { self }
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// The fill behind a selected or hovered row, in the sidebar and the command bar.
/// Light: a white card. Dark: a lighter grey, never darker than the sidebar. Increase Contrast
/// adds an edge, so the selection never depends on a faint fill alone.
struct RowHighlight: View {
    let isSelected: Bool
    var hovering = false
    var radius: CGFloat = CornerRadius.row
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(fill)
            .contrastEdge(in: shape, strength: isSelected ? .selected : (hovering ? .hover : .off))
            .shadow(color: .black.opacity(isSelected && colorScheme == .light ? 0.08 : 0), radius: 1, y: 0.5)
    }

    private var fill: AnyShapeStyle {
        if isSelected {
            return colorScheme == .dark ? AnyShapeStyle(Color.white.opacity(0.12)) : AnyShapeStyle(.background.opacity(0.85))
        }
        return AnyShapeStyle(.primary.opacity(hovering ? (contrast == .increased ? 0.12 : 0.06) : 0))
    }
}

/// How strong an Increase Contrast edge is: a selected surface gets a firm one, a hovered one a lighter one.
enum ContrastEdgeStrength {
    case off, hover, selected

    var opacity: Double {
        switch self {
        case .off: 0
        case .hover: 0.25
        case .selected: 0.45
        }
    }
}

/// With Increase Contrast, an edge around a faint fill, so a selection or a hover never depends on
/// a 6–12% fill alone. Draws nothing otherwise.
private struct ContrastEdge<S: InsettableShape>: ViewModifier {
    let shape: S
    let strength: ContrastEdgeStrength
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.overlay {
            shape
                .strokeBorder(.primary.opacity(contrast == .increased ? strength.opacity : 0), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    /// Adds RowHighlight's Increase Contrast edge to any other selected or hovered fill.
    func contrastEdge<S: InsettableShape>(in shape: S, strength: ContrastEdgeStrength = .selected) -> some View {
        modifier(ContrastEdge(shape: shape, strength: strength))
    }
}

/// The keyboard focus ring of a sidebar row, in RowHighlight's shape, for Full Keyboard Access.
struct RowFocusRing: View {
    var radius: CGFloat = CornerRadius.row

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
            .allowsHitTesting(false)
    }
}
