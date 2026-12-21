// The travel's name, its moves and when a travel plays; the parts are in the ChartTravel+ files.
import SwiftUI

/// One planet's way between two diamond charts: the house it leaves and the
/// house it opens in.
struct ChartMove: Equatable {
    let planet: String
    let from: Int
    let to: Int
    var stays: Bool { from == to }
}

/// The planets dealt out again: when a diamond chart gives way to another,
/// the frame holds still and each planet travels a short inked path from its
/// house in the chart being left to its house in the chart being opened, a
/// beat apart. A planet whose house is the same stays in it; one that keeps
/// its sign (vargottama) pulses once where it lands. The sign numbers change
/// as one ring: the old go, then the new come.
///
/// Everything here is drawn over the chart that is always there, whose own
/// labels are hidden while it plays. Purely visual: the chart's frame,
/// houses, taps and VoiceOver are the destination's throughout.
/// See docs/design/2026-12-20-charts-tab.md, Motion.
enum ChartTravel {
    static let duration = 0.6
    static let stagger = 0.04
    /// A vargottama planet's pulse, after it lands.
    static let pulse = 0.24
    /// Under Reduce Motion: the old chart's labels fade out over the first
    /// half of this, then the new one's fade in.
    static let fade = 0.3
    /// A planet in only one of the charts fades, this long.
    static let fadeOne = 0.15
    /// A pushed screen waits for the push before its planets set off.
    static let appearDelay = 0.35
    #if DEBUG
    /// Frames worked out and orders scored so far: a test hook.
    static var tally = (frames: 0, candidates: 0)
    #endif

    /// Every planet both charts hold, in `ChartPlanet.order`, then any other
    /// in the order the chart being opened lists it.
    static func moves(from: NatalChart, to: NatalChart) -> [ChartMove] {
        let extra = to.planets.map(\.name).filter { !ChartPlanet.order.contains($0) }
        return (ChartPlanet.order + extra).compactMap { name in
            guard let a = from.planets.first(where: { $0.name == name }),
                  let b = to.planets.first(where: { $0.name == name }) else { return nil }
            return ChartMove(planet: name, from: a.house, to: b.house)
        }
    }

    /// A travel plays only when the person changes which chart is shown
    /// (`chosen`), from a chart of theirs that was on screen, while the page
    /// is showing. Another person's chart, a chart that arrives by loading,
    /// and a change on a page out of sight take the new chart as it is.
    static func shouldTravel(from last: ChartStop?, to target: ChartStop, chosen: Bool, pageShowing: Bool, sourceShown: Bool) -> Bool {
        guard let last, chosen, pageShowing, sourceShown else { return false }
        return last != target && last.person == target.person
    }

    /// The Sudarshan wheel draws itself once per person.
    static func sudarshanKey(for chart: NatalChart) -> String { "sudarshan." + KundliReveal.key(for: chart) }
    /// Ashtakavarga counts up once per person.
    static func ashtakavargaKey(for chart: NatalChart) -> String { "ashtakavarga." + KundliReveal.key(for: chart) }
}

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }
    func mixed(with other: CGPoint, _ t: Double) -> CGPoint {
        CGPoint(x: Ink.mix(x, other.x, t), y: Ink.mix(y, other.y, t))
    }
}

extension CGRect {
    var centre: CGPoint { CGPoint(x: midX, y: midY) }
}
