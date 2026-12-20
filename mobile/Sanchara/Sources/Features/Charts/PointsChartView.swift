import SwiftUI

/// Ashtakavarga points in the kundli's own places: each house shows its rashi
/// numeral and its points. The chat's points block and the Ashtakavarga
/// screen both draw this, so the two read the same.
struct PointsChartView: View {
    let ascendant: Rashi
    /// By sign, Aries first.
    let points: [Int]
    /// 0 to 1: how far the numbers have counted up. 1 shows the final points.
    var counted: Double = 1
    /// House numbers ringed in the accent: the strongest.
    var ringed: Set<Int> = []
    /// House numbers ringed in ember, the colour a debilitated planet is
    /// marked with: the weakest.
    var ringedWeak: Set<Int> = []
    /// A total of 30 or more is drawn in the accent, as the chat's key
    /// explains. The Ashtakavarga screen has no such key and turns it off.
    var marksHigh = true

    /// How far a ring's centre line sits inside its house, and how thick it
    /// is: about 3 points of clear space between the ring and the chart's line.
    static let ringGap: CGFloat = 4.5
    static let ringWidth: CGFloat = 1.5

    /// Whether a house's number is drawn in the accent.
    static func tintsHigh(_ value: Int, marksHigh: Bool) -> Bool {
        marksHigh && value >= 30
    }

    /// A house's outline moved inward by `distance` on every side: each edge
    /// shifted along its inward normal, and neighbouring edges met again.
    /// Every house is convex, so the result lies wholly inside it, and two
    /// houses that share an edge get outlines `2 × distance` apart.
    static func inset(house: Int, in rect: CGRect, by distance: CGFloat) -> [CGPoint] {
        let p = KundliGeometry.polygon(house: house).map {
            CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height)
        }
        let n = p.count
        // The sign of the area says which side of each edge is inside.
        let area = (0..<n).reduce(CGFloat(0)) { $0 + p[$1].x * p[($1 + 1) % n].y - p[($1 + 1) % n].x * p[$1].y }
        let side: CGFloat = area > 0 ? 1 : -1
        let edges = (0..<n).map { i -> (start: CGPoint, direction: CGPoint) in
            let a = p[i], b = p[(i + 1) % n]
            let length = hypot(b.x - a.x, b.y - a.y)
            let normal = CGPoint(x: -(b.y - a.y) / length * side, y: (b.x - a.x) / length * side)
            return (CGPoint(x: a.x + normal.x * distance, y: a.y + normal.y * distance), CGPoint(x: b.x - a.x, y: b.y - a.y))
        }
        return (0..<n).map { i in
            let e = edges[(i + n - 1) % n], f = edges[i]
            let cross = e.direction.x * f.direction.y - e.direction.y * f.direction.x
            let dx = f.start.x - e.start.x, dy = f.start.y - e.start.y
            let t = (dx * f.direction.y - dy * f.direction.x) / cross
            return CGPoint(x: e.start.x + t * e.direction.x, y: e.start.y + t * e.direction.y)
        }
    }

    /// The number a house shows while counting up: its points times
    /// `counted`, rounded, never below 0 or above the points.
    static func shown(_ points: Int, counted: Double) -> Int {
        Int((Double(points) * min(1, max(0, counted))).rounded())
    }

    /// A chat block's houses as the view takes them: the first house's rashi
    /// and the points by sign. Nil unless it is twelve houses of numbers
    /// counted on from the first, as the server writes them.
    static func bySign(_ houses: [ChartBlock.House]) -> (ascendant: Rashi, points: [Int])? {
        guard houses.count == 12, let first = houses.first?.rashi else { return nil }
        var points = Array(repeating: 0, count: 12)
        for (index, house) in houses.enumerated() {
            guard house.rashi.rawValue == (first.rawValue + index) % 12,
                  let value = house.items.first.flatMap(Int.init) else { return nil }
            points[house.rashi.rawValue] = value
        }
        return (first, points)
    }

    /// The rashi in a house counted from the Lagna, 1 to 12.
    private func rashi(house: Int) -> Rashi {
        Rashi(rawValue: (ascendant.rawValue + house - 1) % 12) ?? ascendant
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                KundliFrame().stroke(Theme.chartLine, lineWidth: Theme.lineWidth)
                // Each ring is one thin line inside its own house, clear of
                // the chart's lines, so two ringed neighbours read as two. It
                // stops short of the numbers rather than running behind them.
                ForEach(rings, id: \.house) { ring in
                    Path { path in
                        path.addLines(Self.inset(house: ring.house, in: CGRect(x: 0, y: 0, width: side, height: side), by: Self.ringGap))
                        path.closeSubpath()
                    }
                    .stroke(ring.color, style: StrokeStyle(lineWidth: Self.ringWidth, lineJoin: .round))
                    .mask {
                        Self.clearOfLabel(house: ring.house, side: side).fill(style: FillStyle(eoFill: true))
                    }
                }
                ForEach(1...12, id: \.self) { house in
                    let anchor = KundliGeometry.labelAnchor(house: house)
                    let rashi = rashi(house: house)
                    let value = points.indices.contains(rashi.rawValue) ? points[rashi.rawValue] : 0
                    VStack(spacing: 1) {
                        Text("\(rashi.number)")
                            .font(.scaled(size: min(11, side * 0.034), weight: .medium))
                            .foregroundStyle(house == 1 ? Theme.accent : Theme.muted)
                        Text(verbatim: String(Self.shown(value, counted: counted)))
                            .font(.scaled(size: min(16, side * 0.05), weight: .semibold))
                            .foregroundStyle(Self.tintsHigh(value, marksHigh: marksHigh) ? Theme.accent : Theme.fg)
                    }
                    .fixedSize()
                    .position(x: anchor.x * side, y: anchor.y * side)
                }
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// The whole chart with a hole round one house's numeral and number,
    /// sized from their fonts, so that house's ring never crosses them.
    private static func clearOfLabel(house: Int, side: CGFloat) -> Path {
        var path = Path(CGRect(x: 0, y: 0, width: side, height: side))
        let numeral = min(11, side * 0.034), number = min(16, side * 0.05)
        let width = number * 1.4 + 6, height = (numeral + number) * 1.2 + 4
        let anchor = KundliGeometry.labelAnchor(house: house)
        path.addRect(CGRect(x: anchor.x * side - width / 2, y: anchor.y * side - height / 2, width: width, height: height))
        return path
    }

    private var rings: [(house: Int, color: Color)] {
        ringed.sorted().map { ($0, ChartMark.exalted.tint) }
            + ringedWeak.subtracting(ringed).sorted().map { ($0, ChartMark.debilitated.tint) }
    }
}

