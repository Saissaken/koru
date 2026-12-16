import Foundation

/// The places of a reorderable column's items while one is dragged. A lazy list only lays out
/// the rows near the screen, so rows never shown have no frame yet: their places continue the
/// column from the nearest measured row, one row pitch at a time.
public enum ReorderSlots {
    /// `frames` in list order, nil where a row wasn't measured. Nil when none was.
    public static func fill(_ frames: [CGRect?]) -> [CGRect]? {
        let measured = frames.indices.filter { frames[$0] != nil }
        guard let first = measured.first, let firstFrame = frames[first] else { return nil }
        guard measured.count < frames.count else { return frames.compactMap(\.self) }
        let pitch = rowPitch(frames, measured: measured) ?? firstFrame.height
        return frames.indices.map { index in
            if let frame = frames[index] { return frame }
            let nearest = measured.min { abs($0 - index) < abs($1 - index) } ?? first
            let anchor = frames[nearest] ?? firstFrame
            return anchor.offsetBy(dx: 0, dy: CGFloat(index - nearest) * pitch)
        }
    }

    /// The smallest step between two measured neighbors: rows plus spacing, without a folder
    /// header between them.
    private static func rowPitch(_ frames: [CGRect?], measured: [Int]) -> CGFloat? {
        zip(measured, measured.dropFirst())
            .filter { $1 == $0 + 1 }
            .compactMap { pair -> CGFloat? in
                guard let a = frames[pair.0], let b = frames[pair.1] else { return nil }
                let step = b.minY - a.minY
                return step > 0 ? step : nil
            }
            .min()
    }
}
