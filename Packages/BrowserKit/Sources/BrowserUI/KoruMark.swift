import SwiftUI

/// Koru's mark as a line, so it can draw itself: the fern frond unfolding from its stem to the
/// curled tip. Same curve as docs/brand/mark.svg (from brand/round2/korulib.py, "Brote").
struct KoruMarkShape: Shape {
    /// The centerline from the stem's foot to the tip of the curl, in a unit square.
    static let points: [CGPoint] = [
        .init(x: 0.1668, y: 0.8138), .init(x: 0.1666, y: 0.7868), .init(x: 0.1661, y: 0.7599), .init(x: 0.1653, y: 0.7330),
        .init(x: 0.1642, y: 0.7061), .init(x: 0.1629, y: 0.6792), .init(x: 0.1615, y: 0.6522), .init(x: 0.1604, y: 0.6253),
        .init(x: 0.1600, y: 0.5984), .init(x: 0.1610, y: 0.5715), .init(x: 0.1641, y: 0.5447), .init(x: 0.1698, y: 0.5184),
        .init(x: 0.1782, y: 0.4928), .init(x: 0.1887, y: 0.4680), .init(x: 0.2008, y: 0.4440), .init(x: 0.2141, y: 0.4205),
        .init(x: 0.2283, y: 0.3976), .init(x: 0.2430, y: 0.3750), .init(x: 0.2581, y: 0.3527), .init(x: 0.2741, y: 0.3311),
        .init(x: 0.2915, y: 0.3105), .init(x: 0.3103, y: 0.2912), .init(x: 0.3302, y: 0.2731), .init(x: 0.3514, y: 0.2565),
        .init(x: 0.3737, y: 0.2414), .init(x: 0.3970, y: 0.2278), .init(x: 0.4212, y: 0.2160), .init(x: 0.4462, y: 0.2061),
        .init(x: 0.4720, y: 0.1981), .init(x: 0.4982, y: 0.1921), .init(x: 0.5248, y: 0.1882), .init(x: 0.5517, y: 0.1864),
        .init(x: 0.5786, y: 0.1868), .init(x: 0.6054, y: 0.1895), .init(x: 0.6319, y: 0.1945), .init(x: 0.6578, y: 0.2018),
        .init(x: 0.6830, y: 0.2114), .init(x: 0.7071, y: 0.2233), .init(x: 0.7300, y: 0.2375), .init(x: 0.7515, y: 0.2538),
        .init(x: 0.7712, y: 0.2721), .init(x: 0.7889, y: 0.2924), .init(x: 0.8043, y: 0.3145), .init(x: 0.8173, y: 0.3381),
        .init(x: 0.8276, y: 0.3630), .init(x: 0.8349, y: 0.3889), .init(x: 0.8390, y: 0.4155), .init(x: 0.8399, y: 0.4424),
        .init(x: 0.8373, y: 0.4692), .init(x: 0.8312, y: 0.4954), .init(x: 0.8215, y: 0.5205), .init(x: 0.8085, y: 0.5441),
        .init(x: 0.7920, y: 0.5654), .init(x: 0.7725, y: 0.5839), .init(x: 0.7503, y: 0.5991), .init(x: 0.7258, y: 0.6103),
        .init(x: 0.6998, y: 0.6170), .init(x: 0.6730, y: 0.6189), .init(x: 0.6463, y: 0.6155), .init(x: 0.6209, y: 0.6067),
        .init(x: 0.5980, y: 0.5926), .init(x: 0.5789, y: 0.5737), .init(x: 0.5651, y: 0.5506), .init(x: 0.5577, y: 0.5248),
        .init(x: 0.5580, y: 0.4980), .init(x: 0.5664, y: 0.4725), .init(x: 0.5827, y: 0.4513), .init(x: 0.6056, y: 0.4374),
        .init(x: 0.6321, y: 0.4339), .init(x: 0.6573, y: 0.4426), .init(x: 0.6746, y: 0.4629), .init(x: 0.6768, y: 0.4892),
    ]
    /// The line's weight, as a share of the mark's size: thick enough to read at 16 pt.
    static let weight: CGFloat = 0.109

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        let place = { (p: CGPoint) in CGPoint(x: origin.x + p.x * side, y: origin.y + p.y * side) }
        var path = Path()
        let pts = Self.points.map(place)
        guard let first = pts.first else { return path }
        path.move(to: first)
        // Through the midpoints, with each point as the control: a smooth curve from a few points.
        for index in 1..<pts.count - 1 {
            let mid = CGPoint(x: (pts[index].x + pts[index + 1].x) / 2, y: (pts[index].y + pts[index + 1].y) / 2)
            path.addQuadCurve(to: mid, control: pts[index])
        }
        if let last = pts.last { path.addLine(to: last) }
        return path
    }
}

/// The app icon's look, drawn live: the green squircle with the white frond, which unfolds
/// when `progress` goes from 0 to 1.
struct KoruMark: View {
    var progress: CGFloat = 1
    var size: CGFloat = 112

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.184, green: 0.816, blue: 0.561), Color(red: 0.039, green: 0.451, blue: 0.314)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1))
                .shadow(color: Color(red: 0.039, green: 0.451, blue: 0.314).opacity(0.45), radius: size * 0.18, y: size * 0.08)
            KoruMarkShape()
                .trim(from: 0, to: progress)
                .stroke(.white, style: StrokeStyle(lineWidth: size * 0.78 * KoruMarkShape.weight, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.78, height: size * 0.78)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Koru")
    }
}
