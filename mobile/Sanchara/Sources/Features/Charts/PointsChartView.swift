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
    /// House numbers of the strongest houses: washed in the accent, their
    /// points in the accent.
    var strongest: Set<Int> = []
    /// House numbers of the weakest houses: washed in ember, the colour a
    /// debilitated planet is marked with, their points in ember.
    var weakest: Set<Int> = []
    /// A total of 30 or more is drawn in the accent, as the chat's key
    /// explains. The Ashtakavarga screen has no such key and turns it off.
    var marksHigh = true
    /// 0 to 1: how far the strongest and weakest houses' washes have come in.
    /// Their points take their colours with the washes.
    var washed: Double = 1

    /// The colour of a house's points: its mark's colour if it is marked (a
    /// house in both sets reads as strongest), else the accent for a high
    /// total where `marksHigh` is on, else the plain label colour.
    static func numberColour(house: Int, value: Int, strongest: Set<Int>, weakest: Set<Int>, marksHigh: Bool) -> Color {
        if strongest.contains(house) { return Theme.accent }
        if weakest.contains(house) { return ChartMark.debilitated.tint }
        return marksHigh && value >= 30 ? Theme.accent : Theme.fg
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
                // The marked houses are washed as the diamond washes its
                // Lagna, under the lines, so the line between two marked
                // houses still shows.
                ForEach(washes, id: \.house) { wash in
                    KundliGeometry.path(house: wash.house, in: CGRect(x: 0, y: 0, width: side, height: side))
                        .fill(wash.color)
                        .opacity(washed)
                }
                KundliFrame().stroke(Theme.chartLine, lineWidth: Theme.lineWidth)
                ForEach(1...12, id: \.self) { house in
                    let anchor = KundliGeometry.labelAnchor(house: house)
                    let rashi = rashi(house: house)
                    let value = points.indices.contains(rashi.rawValue) ? points[rashi.rawValue] : 0
                    let plain = Self.numberColour(house: house, value: value, strongest: [], weakest: [], marksHigh: marksHigh)
                    let marked = Self.numberColour(house: house, value: value, strongest: strongest, weakest: weakest, marksHigh: marksHigh)
                    let number = Text(verbatim: String(Self.shown(value, counted: counted)))
                        .font(.scaled(size: min(16, side * 0.05), weight: .semibold))
                    VStack(spacing: 1) {
                        Text(verbatim: "\(rashi.number)")
                            .font(.scaled(size: min(11, side * 0.034), weight: .medium))
                            .foregroundStyle(house == 1 ? Theme.accent : Theme.muted)
                        // The mark's colour comes in with its wash.
                        number
                            .foregroundStyle(washed >= 1 ? marked : plain)
                            .overlay {
                                if washed > 0, washed < 1, marked != plain {
                                    number.foregroundStyle(marked).opacity(washed)
                                }
                            }
                    }
                    .fixedSize()
                    .position(x: anchor.x * side, y: anchor.y * side)
                }
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private var washes: [(house: Int, color: Color)] {
        strongest.sorted().map { ($0, Theme.accent.opacity(0.10)) }
            + weakest.subtracting(strongest).sorted().map { ($0, ChartMark.debilitated.tint.opacity(0.14)) }
    }
}
