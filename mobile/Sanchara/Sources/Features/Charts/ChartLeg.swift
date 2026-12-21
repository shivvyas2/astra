// One travel between two stops, with its words looked up once.
import SwiftUI

/// A diamond chart as a travel stop: the chart, its marks, whose it is, and a
/// key that changes only when the chart shown does.
struct ChartStop: Equatable {
    let key: String
    /// The person the chart belongs to: their birth chart's key.
    let person: String
    let chart: NatalChart
    let marks: [String: [ChartMark]]?
    /// The first-sight reveal's key, for a chart that draws itself.
    let reveal: String?

    init(id: ChartID, chart: NatalChart, marks: [String: [ChartMark]]?, birth: NatalChart, reveal: String? = nil) {
        key = "\(id)|\(KundliReveal.key(for: chart))"
        person = KundliReveal.key(for: birth)
        self.chart = chart
        self.marks = marks
        self.reveal = reveal
    }

    init(reading: ChartReading, drawsItself: Bool = false) {
        self.init(id: reading.id, chart: reading.chart, marks: reading.marks, birth: reading.birth,
                  reveal: drawsItself ? KundliReveal.key(for: reading.chart) : nil)
    }

    /// False while it waits to draw itself for the first time: it has not
    /// been on screen.
    @MainActor var wasShown: Bool {
        reveal.map { !MotionGate.shouldPlay($0, .onceEver) } ?? true
    }

    static func == (a: ChartStop, b: ChartStop) -> Bool { a.key == b.key && a.person == b.person }
}

/// One travel, with every word it draws looked up once, when it starts, so
/// a frame does no lookups.
struct ChartLeg {
    struct Mark: Hashable {
        let symbol: String
        let tint: Color
    }

    struct Words: Hashable {
        let full: String
        let short: String
        let marks: [Mark]
        let underlined: Bool
        /// The R in the app's language: the width of a mark's slot.
        let r: String
    }

    struct Side {
        let houses: [KundliHouse]
        let marks: [String: [ChartMark]]?
        let words: [String: Words]

        init(_ stop: ChartStop, script: NameScript) {
            houses = stop.chart.houses
            marks = stop.marks
            let r = L10n.string("R")
            var words: [String: Words] = [:]
            for planet in stop.chart.planets {
                let list = KundliLabels.marks(of: planet, in: stop.marks)
                words[planet.name] = Words(
                    full: planet.name(in: script),
                    short: planet.chartLabel(in: script),
                    marks: ChartMark.superscriptOrder.filter(list.contains).compactMap { mark in
                        mark.drawnSymbol.map { Mark(symbol: $0, tint: mark.tint) }
                    },
                    underlined: stop.marks?[planet.name]?.contains(where: \.underlines) ?? false,
                    r: r
                )
            }
            self.words = words
        }

        /// The house a planet is in.
        func house(of name: String) -> Int? {
            houses.first { $0.planets.contains { $0.name == name } }?.number
        }
    }

    /// Where an interrupted leg had drawn everything, in fractions of the
    /// chart's side, so a new size keeps it.
    struct Carried {
        struct Label {
            let unit: CGPoint
            let box: CGSize
            let look: ChartLook
            let house: Int
            var opacity: Double = 1
            var scale: CGFloat = 1
            var mark: CGPoint?
            var atRest = true
        }
        var planets: [String: Label] = [:]
        var numerals: [Int: Label] = [:]
    }

    let target: ChartStop
    let moves: [ChartMove]
    let from: Side
    let to: Side
    /// Reduce Motion: the old labels fade out where they stand, then the new fade in.
    let fades: Bool
    /// The chart being left as it was laid out on screen, when it was.
    let source: ChartFrames?
    let carried: Carried?
    /// The scene and resolved text, kept for the leg.
    let cache = ChartTravelCache()

    init(from: ChartStop, to: ChartStop, script: NameScript, fades: Bool, source: ChartFrames? = nil) {
        target = to
        moves = ChartTravel.moves(from: from.chart, to: to.chart)
        self.from = Side(from, script: script)
        self.to = Side(to, script: script)
        self.fades = fades
        self.source = source
        carried = nil
    }

    /// A new leg from wherever `old` had drawn each label at `t`. Without a
    /// frame of `old` drawn yet, from the chart it was going to.
    init(interrupting old: ChartLeg, at t: Double, to: ChartStop, script: NameScript, fades: Bool) {
        target = to
        from = Side(old.target, script: script)
        self.to = Side(to, script: script)
        self.fades = fades
        source = nil
        guard let scene = old.cache.scene else {
            moves = ChartTravel.moves(from: old.target.chart, to: to.chart)
            carried = nil
            return
        }
        var carried = Carried()
        let side = max(scene.rect.width, 1)
        func unit(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - scene.rect.minX) / side, y: (p.y - scene.rect.minY) / side) }
        // The more visible of two looks mid-change is the one carried.
        for item in ChartTravel.frame(scene, at: t, ducks: false).sorted(by: { $0.opacity < $1.opacity }) {
            let house = scene.house(at: item.centre) ?? item.house ?? 1
            // As strong and as large as it was drawn: a fade or a pulse goes on from there.
            let label = Carried.Label(unit: unit(item.centre), box: item.box, look: item.look, house: house,
                                      opacity: item.opacity, scale: item.scale, mark: item.mark, atRest: item.atRest)
            switch item.id {
            case .planet(let name): carried.planets[name] = label
            case .numeral(let number): carried.numerals[number] = label
            case .mark: break
            }
        }
        self.carried = carried
        let names = ChartPlanet.order + to.chart.planets.map(\.name).filter { !ChartPlanet.order.contains($0) }
        moves = names.compactMap { name in
            guard let here = carried.planets[name], let there = to.chart.planets.first(where: { $0.name == name }) else { return nil }
            return ChartMove(planet: name, from: here.house, to: there.house)
        }
    }

    /// When every planet is home.
    var settles: Double {
        if fades { return ChartTravel.fade }
        if let scene = cache.scene { return max(scene.settles, plannedSettles) }
        return plannedSettles
    }

    /// Before the first frame, from the order alone.
    private var plannedSettles: Double {
        let slots = ChartTravel.slots(moves)
        return slots.max().map { ChartTravel.lands($0, count: moves.count) } ?? ChartTravel.duration
    }

    /// When the overlay can go: every planet home, any pulse done, and any
    /// planet in only one chart faded.
    var length: Double {
        if fades { return ChartTravel.fade }
        if let scene = cache.scene { return max(scene.length, plannedLength) }
        return plannedLength
    }

    private var plannedLength: Double {
        let slots = ChartTravel.slots(moves)
        let pulses = moves.indices.filter { to.words[moves[$0].planet]?.underlined == true }
            .map { ChartTravel.lands(slots[$0], count: moves.count) + ChartTravel.pulse }
        let names = Set(moves.map(\.planet))
        let lone = Set(to.words.keys).union(from.words.keys).subtracting(names).isEmpty ? 0 : ChartTravel.duration
        return max(([settles] + pulses).max() ?? 0, lone)
    }

    /// A light tap as the planets settle, only when one of them moved.
    var tapsOnSettle: Bool { !fades && moves.contains { !$0.stays } }
}
