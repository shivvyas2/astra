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
                // Each ring sits inside its own house, so two ringed houses
                // side by side never share, or paint over, an edge.
                ForEach(rings, id: \.house) { ring in
                    RingedHouse(house: ring.house)
                        .stroke(ring.color, lineWidth: 5)
                        .clipShape(RingedHouse(house: ring.house))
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
                            .foregroundStyle(value >= 30 ? Theme.accent : Theme.fg)
                    }
                    .fixedSize()
                    .position(x: anchor.x * side, y: anchor.y * side)
                }
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private var rings: [(house: Int, color: Color)] {
        ringed.sorted().map { ($0, ChartMark.exalted.tint) }
            + ringedWeak.subtracting(ringed).sorted().map { ($0, ChartMark.debilitated.tint) }
    }
}

/// One house's outline, for its ring.
private struct RingedHouse: Shape {
    let house: Int
    func path(in rect: CGRect) -> Path { KundliGeometry.path(house: house, in: rect) }
}
