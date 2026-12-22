/// Where the profile switcher's icons go at the foot of the sidebar: one row while there's room
/// for them, New Profile and the private icon that shows on hover; else as many even rows as it
/// takes. It never needs more than the width it's given: a row wider than the sidebar pushes
/// everything in the sidebar past both its edges.
public struct ProfileIconRows: Equatable, Sendable {
    /// An icon's size: easy to hit.
    public static let iconWidth = 32.0
    public static let iconHeight = 28.0
    public static let spacing = 4.0

    public let count: Int
    /// Icons in a full row.
    public let columns: Int
    public let rows: Int

    public init(count: Int, width: Double) {
        self.count = max(count, 0)
        // New Profile keeps its place at the end of the last row.
        let fitting = width.isFinite ? max(1, Int((width - Self.iconWidth) / (Self.iconWidth + Self.spacing))) : Int.max
        if self.count < fitting {
            columns = max(self.count, 1)
            rows = 1
        } else {
            // Two rows at least, so the private icon has room above New Profile.
            rows = max(2, (self.count + fitting - 1) / fitting)
            columns = max(1, (self.count + rows - 1) / rows)
        }
    }

    public var height: Double { Self.offset(rows, Self.iconHeight) - Self.spacing }

    /// The leading, top corner of the icon at `index`.
    public func origin(of index: Int) -> (x: Double, y: Double) {
        (Self.offset(index % columns, Self.iconWidth), Self.offset(index / columns, Self.iconHeight))
    }

    /// New Profile: at the end of the last row.
    public func newProfileOrigin(width: Double) -> (x: Double, y: Double) {
        (width - Self.iconWidth, height - Self.iconHeight)
    }

    /// The private icon: after the last profile in a single row, else above New Profile.
    public func privateOrigin(width: Double) -> (x: Double, y: Double) {
        rows == 1 ? (Self.offset(count, Self.iconWidth), 0)
            : (width - Self.iconWidth, Self.offset(rows - 2, Self.iconHeight))
    }

    private static func offset(_ steps: Int, _ size: Double) -> Double { Double(steps) * (size + spacing) }
}
