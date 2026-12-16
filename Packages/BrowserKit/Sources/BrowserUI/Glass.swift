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
