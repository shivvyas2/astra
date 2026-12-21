// The scene a leg is planned from: label ids, looks, places and the stops.
import SwiftUI

/// A label the chart reports its place for: a planet's name or a house's
/// sign number.
enum ChartLabelID: Hashable {
    case planet(String)
    case numeral(Int)
    /// A planet's marks, beside its name.
    case mark(String)
}

/// Where the chart's own stacks put each label, as laid out on screen.
struct ChartLabelAnchors: PreferenceKey {
    static let defaultValue: [ChartLabelID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [ChartLabelID: Anchor<CGRect>], nextValue: () -> [ChartLabelID: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The label places of one chart at one size, in its own coordinates.
struct ChartFrames: Equatable {
    var size: CGSize
    var rects: [ChartLabelID: CGRect]
}

/// How a label looks: what it says, in which face and size. Text is
/// resolved once per look.
enum ChartLook: Hashable {
    /// `numeral`: the chart's sign-number size, which sets the marks' size.
    case planet(ChartLeg.Words, full: Bool, size: CGFloat, numeral: CGFloat)
    case numeral(String, lagna: Bool, size: CGFloat)
}

/// A leg's planets and numbers, each from where it stands in the chart
/// being left to where it stands in the chart being opened.
struct ChartScene {
    struct End {
        var centre: CGPoint
        var box: CGSize
        let look: ChartLook
        /// How strongly it was drawn, and at what size: other than 1 only
        /// for a label an interrupted leg left part-way through a fade or a pulse.
        var opacity: Double = 1
        var scale: CGFloat = 1
        /// Where its marks start, from its centre, as the chart laid them out.
        var mark: CGPoint?
        /// A place a label stands at rest. False for where an interrupted leg
        /// caught a planet in flight: it is still on its way from there.
        var still = true

        /// Drawn as the chart draws it.
        var plain: Bool { opacity >= 1 && scale == 1 }
    }

    struct Planet {
        let name: String
        let slot: Int
        let houses: Set<Int>
        let from: End?
        let to: End?
        let pulses: Bool
        /// How far the arc bends: enough for a planet coming the other way to
        /// pass beside it.
        let lift: CGFloat
    }

    struct Numeral {
        let house: Int
        let from: End?
        let to: End?
    }

    /// Which way one planet steps aside for another.
    struct Aside {
        /// Up and down, else left and right.
        let vertical: Bool
        /// +1: the one listed first goes down (or right) of the other.
        let sign: CGFloat
    }

    let rect: CGRect
    /// The moves the slots are counted over.
    let count: Int
    /// When the last planet is home: the clock the sign numbers change on.
    var settles: Double = ChartTravel.duration
    /// When the last pulse and fade are done.
    var length: Double = ChartTravel.duration
    /// For each pair of planets that come close, which way they part, fixed
    /// for the whole leg so a nudge never flips: by their places in `planets`.
    var asides: [Aside?] = []
    /// Each planet's nudge through the leg, worked out once on a fine
    /// clock and never changing faster than `ChartTravel.nudgeRate`.
    var nudges: [[CGPoint]] = []
    static let nudgeStep = 1.0 / 120
    let fades: Bool
    let planets: [Planet]
    let numerals: [Numeral]

    func aside(_ i: Int, _ j: Int) -> Aside? {
        asides.isEmpty ? nil : asides[min(i, j) * planets.count + max(i, j)]
    }

    /// The house a point falls in.
    func house(at point: CGPoint) -> Int? {
        (1...12).first { KundliGeometry.path(house: $0, in: rect).contains(point) }
    }
}
