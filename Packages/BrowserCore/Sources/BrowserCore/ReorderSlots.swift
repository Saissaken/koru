import Foundation

/// The places of a reorderable column's items while one is dragged. A lazy list only lays out
/// the rows near the screen, so rows never shown have no frame yet: their places continue the
/// column from the nearest measured row, one row pitch at a time. Works on the rows' tops (y),
/// since CGRect's geometry comes from CoreGraphics, which BrowserCore doesn't import.
public enum ReorderSlots {
    /// `tops` in list order, nil where a row wasn't measured. `fallbackPitch` is the step when no
    /// two neighbors were measured, like a row's height. Nil when no row was measured.
    public static func fill(_ tops: [Double?], fallbackPitch: Double) -> [Double]? {
        let measured = tops.indices.filter { tops[$0] != nil }
        guard let first = measured.first else { return nil }
        let pitch = rowPitch(tops, measured: measured) ?? fallbackPitch
        return tops.indices.map { index in
            if let top = tops[index] { return top }
            let nearest = measured.min { abs($0 - index) < abs($1 - index) } ?? first
            return (tops[nearest] ?? 0) + Double(index - nearest) * pitch
        }
    }

    /// The smallest step between two measured neighbors: a row plus spacing, without a folder
    /// header between them.
    private static func rowPitch(_ tops: [Double?], measured: [Int]) -> Double? {
        var smallest: Double?
        for (a, b) in zip(measured, measured.dropFirst()) where b == a + 1 {
            guard let upper = tops[a], let lower = tops[b] else { continue }
            let step = lower - upper
            if step > 0, step < (smallest ?? .greatestFiniteMagnitude) { smallest = step }
        }
        return smallest
    }
}
