import SwiftUI
import UIKit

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
/// its sign (vargottama) pulses once where it lands. The sign numbers move
/// with their houses' planets and change after the old one has gone.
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

    /// How far the planet in `index` of `count` slots has travelled at `t`
    /// seconds, 0 to 1, eased. Each slot sets off `stagger` after the one
    /// before, and the last is home at `duration`.
    static func progress(of index: Int, count: Int, at t: Double) -> Double {
        ease(Ink.phase(t, Double(index) * stagger, lands(index, count: count)))
    }

    /// When the planet in slot `index` of `count` lands.
    static func lands(_ index: Int, count: Int) -> Double {
        Double(index) * stagger + span(count)
    }

    /// One planet's own travel time. With more planets than the stagger
    /// allows for it stops shrinking, and the last lands later.
    private static func span(_ count: Int) -> Double {
        max(duration - stagger * Double(max(count - 1, 0)), 0.05)
    }

    /// The app's easing, `Theme.ease`'s `cubic-bezier(0.22, 1, 0.36, 1)`, as a
    /// function a drawing can call.
    static func ease(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        guard x > 0, x < 1 else { return x }
        let (x1, y1, x2, y2) = (0.22, 1.0, 0.36, 1.0)
        func bezier(_ s: Double, _ a: Double, _ b: Double) -> Double {
            3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s
        }
        // x(s) only grows, so halving finds s.
        var low = 0.0, high = 1.0
        for _ in 0..<30 {
            let mid = (low + high) / 2
            if bezier(mid, x1, x2) < x { low = mid } else { high = mid }
        }
        return bezier((low + high) / 2, y1, y2)
    }

    /// Where a travelling planet is in `rect`: from the leaving house's label
    /// anchor to the opening house's, on a shallow arc.
    static func point(for move: ChartMove, progress: Double, in rect: CGRect) -> CGPoint {
        let a = KundliGeometry.labelAnchor(house: move.from), b = KundliGeometry.labelAnchor(house: move.to)
        let start = CGPoint(x: rect.minX + a.x * rect.width, y: rect.minY + a.y * rect.height)
        let end = CGPoint(x: rect.minX + b.x * rect.width, y: rect.minY + b.y * rect.height)
        return path(from: start, to: end, progress: progress, lift: min(hypot(end.x - start.x, end.y - start.y) * 0.16, rect.width * 0.05))
    }

    /// A point on the arc from `start` to `end`: pushed `lift` to the left of
    /// the way it travels at the middle, not at all at either end. Two planets
    /// trading places travel opposite ways, so they pass on opposite sides.
    static func path(from start: CGPoint, to end: CGPoint, progress: Double, lift: CGFloat) -> CGPoint {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        let straight = CGPoint(x: Ink.mix(start.x, end.x, progress), y: Ink.mix(start.y, end.y, progress))
        guard length > 0.5 else { return straight }
        let push = lift * CGFloat(sin(progress * .pi))
        return CGPoint(x: straight.x + dy / length * push, y: straight.y - dx / length * push)
    }

    // MARK: - Who sets off when

    /// Each move's slot: when it sets off, `slot * stagger` seconds in.
    ///
    /// A planet starts in its traditional place in the order, then:
    /// - one that keeps its house while the house's stack changes around it
    ///   starts at once, and so does any planet leaving that house;
    /// - every planet in a house sets off no later than any planet arriving
    ///   there, so a resident is gone before its visitor lands. Two planets
    ///   trading houses so start together, and pass on opposite sides.
    static func slots(_ moves: [ChartMove]) -> [Int] {
        var slots = Array(moves.indices)
        let changing = Set(moves.filter { !$0.stays }.flatMap { [$0.from, $0.to] })
        let held = Set(moves.filter { $0.stays && changing.contains($0.from) }.map(\.from))
        for (index, move) in moves.enumerated() where held.contains(move.from) { slots[index] = 0 }
        clearTheWay(&slots, moves)
        return slots
    }

    /// Lowers every resident's slot to that of the earliest planet arriving
    /// in its house, until nothing changes. Slots only ever go down, so it ends.
    private static func clearTheWay(_ slots: inout [Int], _ moves: [ChartMove]) {
        var changed = true
        while changed {
            changed = false
            for (a, arrival) in moves.enumerated() where !arrival.stays {
                for (r, resident) in moves.enumerated() where r != a && resident.from == arrival.to && slots[r] > slots[a] {
                    slots[r] = slots[a]
                    changed = true
                }
            }
        }
    }

    /// Planets arriving in one house land farthest first, so none overtakes
    /// another on the way in: within each house's arrivals, one whose place
    /// lies farther along their common way never sets off later than one
    /// nearer. Slots only go down, and residents are cleared again after, so
    /// a resident still leaves no later than any planet arriving in its house.
    static func convoy(_ slots: [Int], _ moves: [ChartMove], starts: [String: CGPoint], ends: [String: CGPoint]) -> [Int] {
        var out = slots
        var changed = true
        while changed {
            let before = out
            for house in Set(moves.map(\.to)) {
                let group = moves.indices.filter { !moves[$0].stays && moves[$0].to == house
                    && starts[moves[$0].planet] != nil && ends[moves[$0].planet] != nil }
                guard group.count > 1 else { continue }
                var way = CGPoint.zero
                for index in group {
                    let a = starts[moves[index].planet]!, b = ends[moves[index].planet]!
                    let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
                    way = CGPoint(x: way.x + (b.x - a.x) / length, y: way.y + (b.y - a.y) / length)
                }
                let along = { (index: Int) -> CGFloat in
                    let b = ends[moves[index].planet]!
                    return b.x * way.x + b.y * way.y
                }
                // Nearest first; each farther one no later than any before it.
                var earliest = Int.max
                for index in group.sorted(by: { along($0) < along($1) }) {
                    earliest = min(earliest, out[index])
                    out[index] = earliest
                }
            }
            clearTheWay(&out, moves)
            changed = out != before
        }
        return out
    }

    /// When each house's sign number moves to its new place: with the last
    /// planet to leave the house (or with those that rearrange in it), or,
    /// in a house that had none, with the first to arrive. Houses whose stack
    /// does not change are not listed: their numbers do not move.
    static func numeralSlots(_ moves: [ChartMove]) -> [Int: Int] {
        let slots = slots(moves)
        var out: [Int: Int] = [:]
        let changing = Set(moves.filter { !$0.stays }.flatMap { [$0.from, $0.to] })
        for house in changing {
            let residents = moves.indices.filter { moves[$0].from == house }.map { slots[$0] }
            let arrivals = moves.indices.filter { moves[$0].to == house && !moves[$0].stays }.map { slots[$0] }
            out[house] = residents.max() ?? arrivals.min() ?? 0
        }
        return out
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

    // MARK: - A frame

    /// One thing drawn in a frame: a planet's label or a house's sign number,
    /// as one of its two ends looks.
    struct Item {
        enum End { case from, to }
        let id: ChartLabelID
        let end: End
        let look: ChartLook
        var centre: CGPoint
        let box: CGSize
        var opacity: Double
        var scale: CGFloat = 1
        /// The same in both charts, in the same place: nothing changes for it.
        var unchanged = false
        /// Drawn exactly at one of its ends.
        var atRest = false
        /// The houses it leaves and enters.
        var houses: Set<Int> = []

        var isPlanet: Bool { if case .planet = id { true } else { false } }
        var name: String { if case .planet(let name) = id { name } else { "" } }
        var house: Int? { if case .numeral(let house) = id { house } else { nil } }
        var rect: CGRect {
            CGRect(x: centre.x - box.width * scale / 2, y: centre.y - box.height * scale / 2,
                   width: box.width * scale, height: box.height * scale)
        }
    }

    /// Everything drawn at `t` seconds. Before 0 the chart being left stands
    /// as it was; from the leg's end the chart being opened stands exactly as
    /// it draws itself.
    static func frame(_ scene: ChartScene, at t: Double) -> [Item] {
        frame(scene, at: t, ducks: true)
    }

    /// `ducks`: whether sign numbers give way to labels passing over them.
    /// An interrupted leg carries them as they stand, before giving way.
    static func frame(_ scene: ChartScene, at t: Double, ducks: Bool) -> [Item] {
        let count = max(scene.count, 1)
        let out = 1 - Ink.easeInOut(Ink.phase(t, 0, fade / 2))
        let into = Ink.easeInOut(Ink.phase(t, fade / 2, fade))
        var items: [Item] = []

        func ends(_ id: ChartLabelID, _ a: ChartScene.End, _ b: ChartScene.End, from: Double, to: Double, houses: Set<Int>, at centre: CGPoint? = nil) {
            if from > 0 { items.append(Item(id: id, end: .from, look: a.look, centre: centre ?? a.centre, box: a.box, opacity: from, atRest: centre == nil, houses: houses)) }
            if to > 0 { items.append(Item(id: id, end: .to, look: b.look, centre: centre ?? b.centre, box: b.box, opacity: to, atRest: centre == nil, houses: houses)) }
        }

        for planet in scene.planets {
            let id = ChartLabelID.planet(planet.name)
            switch (planet.from, planet.to) {
            case let (a?, b?):
                if a.look == b.look, a.centre.distance(to: b.centre) < 0.5 {
                    items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: 1, unchanged: true, atRest: true, houses: planet.houses))
                } else if scene.fades {
                    ends(id, a, b, from: out, to: into, houses: planet.houses)
                } else {
                    let p = progress(of: planet.slot, count: count, at: t)
                    let here = path(from: a.centre, to: b.centre, progress: p, lift: planet.lift)
                    // The planet keeps its old form until halfway, where it moves fastest.
                    let end = p < 0.5 ? a : b
                    let landed = lands(planet.slot, count: count)
                    let beat = planet.pulses ? sin(Ink.phase(t, landed, landed + pulse) * .pi) : 0
                    items.append(Item(id: id, end: p < 0.5 ? .from : .to, look: end.look, centre: here, box: end.box, opacity: 1,
                                      scale: 1 + 0.14 * beat, atRest: p == 0 || p == 1, houses: planet.houses))
                }
            case let (a?, nil):
                let shown = scene.fades ? out : 1 - Ink.easeInOut(Ink.phase(t, 0, fadeOne))
                if shown > 0 { items.append(Item(id: id, end: .from, look: a.look, centre: a.centre, box: a.box, opacity: shown, atRest: true, houses: planet.houses)) }
            case let (nil, b?):
                let shown = scene.fades ? into : Ink.easeInOut(Ink.phase(t, duration - fadeOne, duration))
                if shown > 0 { items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: shown, atRest: true, houses: planet.houses)) }
            case (nil, nil):
                break
            }
        }

        if !scene.fades { makeWay(&items, scene) }

        // A sign number gives way while a label that has not settled passes
        // over it, and comes back as the label settles.
        let movers: [(rect: CGRect, weight: CGFloat)] = scene.fades ? [] : items.compactMap { item in
            guard let planet = scene.planets.first(where: { $0.name == item.name }) else { return nil }
            let home = planet.to?.centre ?? planet.from?.centre ?? item.centre
            let away = planet.to == nil ? 1 : min(item.centre.distance(to: home) / 2, 1)
            return away > 0 ? (item.rect, away * CGFloat(item.opacity)) : nil
        }
        func giving(_ item: Item) -> Item {
            let duck = movers.map { mover -> CGFloat in
                let a = item.rect, b = mover.rect
                let gap = max(max(a.minX - b.maxX, b.minX - a.maxX), max(a.minY - b.maxY, b.minY - a.maxY))
                return min(max(1 - gap / 4, 0), 1) * mover.weight
            }.max() ?? 0
            guard duck > 0 else { return item }
            var given = item
            given.opacity = item.opacity * Double(1 - duck)
            return given
        }
        let planetCount = items.count

        for numeral in scene.numerals {
            let id = ChartLabelID.numeral(numeral.house)
            guard let a = numeral.from, let b = numeral.to else {
                if let b = numeral.to { items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: 1, atRest: true)) }
                continue
            }
            if a.look == b.look, a.centre.distance(to: b.centre) < 0.5, a.opacity >= 1 {
                items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: 1, unchanged: true, atRest: true))
            } else if scene.fades {
                ends(id, a, b, from: out * a.opacity, to: into, houses: [numeral.house])
            } else {
                let slot = numeral.slot ?? 0
                let p = progress(of: slot, count: count, at: t)
                let raw = Ink.phase(t, Double(slot) * stagger, lands(slot, count: count))
                let here = a.centre.mixed(with: b.centre, p)
                if a.look == b.look {
                    items.append(Item(id: id, end: .to, look: b.look, centre: here, box: b.box, opacity: Ink.mix(a.opacity, 1, p),
                                      atRest: p == 0 || p == 1))
                } else {
                    // The old number goes before the new one comes.
                    ends(id, a, b, from: (1 - Ink.phase(raw, 0, 0.35)) * a.opacity, to: Ink.phase(raw, 0.35, 0.7),
                         houses: [numeral.house], at: here)
                }
            }
        }
        if ducks { for index in planetCount..<items.count { items[index] = giving(items[index]) } }
        return items.filter { $0.opacity > 0 }
    }

    /// Planets in flight step aside for one another: where two labels would
    /// overlap, the one farther from home moves out of the way, along the
    /// shorter way out, by just enough. Settled labels never move, and a
    /// planet at home is never pushed, so the last frame is the chart's own.
    private static func makeWay(_ items: inout [Item], _ scene: ChartScene) {
        let homes = Dictionary(scene.planets.compactMap { planet in (planet.to ?? planet.from).map { (planet.name, $0.centre) } },
                               uniquingKeysWith: { a, _ in a })
        func away(_ item: Item) -> CGFloat {
            guard !item.atRest, let home = homes[item.name] else { return 0 }
            return item.centre.distance(to: home)
        }
        let planets = items.indices.filter { items[$0].isPlanet && items[$0].opacity > 0.05 }
        for _ in 0..<8 {
            var moved = false
            for (n, i) in planets.enumerated() {
                for j in planets[(n + 1)...] {
                    let a = items[i].rect.insetBy(dx: -0.5, dy: -0.5), b = items[j].rect.insetBy(dx: -0.5, dy: -0.5)
                    guard a.intersects(b) else { continue }
                    let farA = away(items[i]), farB = away(items[j])
                    guard farA > 0.01 || farB > 0.01 else { continue }
                    let overlap = a.intersection(b)
                    // The shorter way out, apart from where the other stands.
                    let dx = items[i].centre.x - items[j].centre.x, dy = items[i].centre.y - items[j].centre.y
                    let push = overlap.width < overlap.height
                        ? CGPoint(x: (dx < 0 || (dx == 0 && i < j) ? -1 : 1) * overlap.width, y: 0)
                        : CGPoint(x: 0, y: (dy < 0 || (dy == 0 && i < j) ? -1 : 1) * overlap.height)
                    // The one farther from home gives way; two equally far share it.
                    let share = farA + farB > 0 ? farA / (farA + farB) : 0.5
                    items[i].centre = items[i].centre + CGPoint(x: push.x * share, y: push.y * share)
                    items[j].centre = items[j].centre - CGPoint(x: push.x * (1 - share), y: push.y * (1 - share))
                    moved = true
                }
            }
            if !moved { break }
        }
    }

    // MARK: - Drawing

    /// One frame of `leg` at `t` seconds over a chart laid out as
    /// `destination` reports. The places and the text are worked out on the
    /// first frame for this size and kept; a frame only positions and draws.
    static func draw(_ leg: ChartLeg, destination: ChartFrames?, glyphSize: CGFloat, numeralSize: CGFloat,
                     in context: GraphicsContext, size: CGSize, at t: Double) {
        let scene = leg.cache.scene(for: leg, destination: destination, glyphSize: glyphSize, numeralSize: numeralSize, in: context, size: size)
        if !scene.fades {
            let count = max(scene.count, 1)
            for (index, planet) in scene.planets.enumerated() {
                guard let a = planet.from, let b = planet.to, a.centre.distance(to: b.centre) > 4 else { continue }
                let p = progress(of: planet.slot, count: count, at: t)
                guard p > 0, p < 1 else { continue }
                let line = (0...16).map { path(from: a.centre, to: b.centre, progress: Double($0) / 16, lift: planet.lift) }
                Ink.draw(line, in: context, progress: p, style: .init(
                    color: Theme.fg, opacity: 0.4 * (1 - p), width: 1.3, wobble: 0.8, overshoot: 0, seed: 70 + Double(index) * 5
                ))
            }
        }
        for item in frame(scene, at: t) where item.opacity > 0 {
            guard let resolved = leg.cache.resolved[item.look] else { continue }
            var layer = context
            layer.opacity = item.opacity
            layer.translateBy(x: item.centre.x, y: item.centre.y)
            layer.scaleBy(x: item.scale, y: item.scale)
            // Top leading at the place the chart's own stacks give it.
            let corner = CGPoint(x: -item.box.width / 2, y: -item.box.height / 2)
            layer.draw(resolved.text, at: corner, anchor: .topLeading)
            if resolved.underlined {
                layer.fill(Path(CGRect(x: corner.x, y: -corner.y, width: item.box.width, height: 1)), with: .color(Theme.accent))
            }
            if let marks = resolved.marks {
                layer.draw(marks, at: CGPoint(x: item.box.width / 2 - resolved.slot + 5, y: corner.y - 3), anchor: .topLeading)
            }
        }
    }
}

/// A label the chart reports its place for: a planet's name or a house's
/// sign number.
enum ChartLabelID: Hashable {
    case planet(String)
    case numeral(Int)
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
        /// How strongly it was drawn: below 1 only for a sign number an
        /// interrupted leg left part-way through changing.
        var opacity: Double = 1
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
        /// Nil: its house's stack does not change.
        let slot: Int?
        let from: End?
        let to: End?
    }

    let rect: CGRect
    /// The moves the slots are counted over.
    let count: Int
    let fades: Bool
    let planets: [Planet]
    let numerals: [Numeral]

    /// The house a point falls in.
    func house(at point: CGPoint) -> Int? {
        (1...12).first { KundliGeometry.path(house: $0, in: rect).contains(point) }
    }
}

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
        }
        var planets: [String: Label] = [:]
        var numerals: [Int: Label] = [:]
    }

    let origin: ChartStop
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
        origin = from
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
        origin = old.target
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
        for item in ChartTravel.frame(scene, at: t, ducks: false).sorted(by: { $0.opacity < $1.opacity })
        where item.opacity >= 0.5 || !item.isPlanet {
            let house = scene.house(at: item.centre) ?? item.house ?? 1
            let label = Carried.Label(unit: unit(item.centre), box: item.box, look: item.look, house: house,
                                      opacity: item.isPlanet ? 1 : item.opacity)
            switch item.id {
            case .planet(let name): carried.planets[name] = label
            case .numeral(let number): carried.numerals[number] = label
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
        let slots = ChartTravel.slots(moves)
        return slots.max().map { ChartTravel.lands($0, count: moves.count) } ?? ChartTravel.duration
    }

    /// When the overlay can go: every planet home, any pulse done, and any
    /// planet in only one chart faded.
    var length: Double {
        if fades { return ChartTravel.fade }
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

/// A leg's scene and resolved text, built on its first frame and kept while
/// the size, the display scale and the text size stay the same.
final class ChartTravelCache: @unchecked Sendable {
    struct Resolved {
        let text: GraphicsContext.ResolvedText
        let box: CGSize
        let underlined: Bool
        let marks: GraphicsContext.ResolvedText?
        /// The R's width, where the marks start.
        let slot: CGFloat
    }

    private struct Key: Equatable {
        let size: CGSize
        let scale: CGFloat
        let typeSize: DynamicTypeSize
        let destination: ChartFrames?
    }

    private var key: Key?
    private(set) var scene: ChartScene?
    private(set) var resolved: [ChartLook: Resolved] = [:]
    /// How many looks have been resolved: a test hook.
    private(set) var resolves = 0
    /// How many looks the scene draws.
    var looks: Int {
        guard let scene else { return 0 }
        let ends = scene.planets.flatMap { [$0.from, $0.to] } + scene.numerals.flatMap { [$0.from, $0.to] }
        return Set(ends.compactMap { $0?.look }).count
    }

    func scene(for leg: ChartLeg, destination: ChartFrames?, glyphSize: CGFloat, numeralSize: CGFloat,
               in context: GraphicsContext, size: CGSize) -> ChartScene {
        let key = Key(size: size, scale: context.environment.displayScale, typeSize: context.environment.dynamicTypeSize,
                      destination: destination?.size == size ? destination : nil)
        if key == self.key, let scene { return scene }
        if self.key?.scale != key.scale || self.key?.typeSize != key.typeSize { resolved = [:] }
        self.key = key
        let scene = build(leg, destination: key.destination, glyphSize: glyphSize, numeralSize: numeralSize, in: context, size: size)
        self.scene = scene
        return scene
    }

    @discardableResult
    private func resolve(_ look: ChartLook, in context: GraphicsContext) -> Resolved {
        if let done = resolved[look] { return done }
        resolves += 1
        let room = CGSize(width: 400, height: 400)
        func font(_ size: CGFloat, _ weight: Font.Weight) -> Font {
            BrutFont.scaled(size: size, weight: weight).font(at: context.environment.dynamicTypeSize)
        }
        let done: Resolved
        switch look {
        case let .planet(words, full, size, numeral):
            let text = context.resolve(Text(verbatim: full ? words.full : words.short).font(font(size, .semibold)).foregroundStyle(Theme.fg))
            var marks: GraphicsContext.ResolvedText?
            var slot: CGFloat = 0
            if !words.marks.isEmpty {
                let markFont = font(max(7, numeral - 3), .medium)
                slot = context.resolve(Text(verbatim: words.r).font(markFont)).measure(in: room).width
                marks = context.resolve(words.marks.reduce(Text(verbatim: "")) { $0 + Text(verbatim: $1.symbol).foregroundStyle($1.tint) }.font(markFont))
            }
            done = Resolved(text: text, box: text.measure(in: room), underlined: words.underlined, marks: marks, slot: slot)
        case let .numeral(number, lagna, size):
            let text = context.resolve(Text(verbatim: number).font(font(size, .medium)).foregroundStyle(lagna ? Theme.accent : Theme.muted))
            done = Resolved(text: text, box: text.measure(in: room), underlined: false, marks: nil, slot: 0)
        }
        resolved[look] = done
        return done
    }

    private func build(_ leg: ChartLeg, destination: ChartFrames?, glyphSize: CGFloat, numeralSize: CGFloat,
                       in context: GraphicsContext, size: CGSize) -> ChartScene {
        let side = min(size.width, size.height)
        let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
        let numeral = min(numeralSize, side * 0.034)

        let opening = ends(of: leg.to, frames: destination, rect: rect, numeral: numeral, glyphSize: glyphSize, in: context)
        var leaving: [ChartLabelID: ChartScene.End]
        if let carried = leg.carried {
            leaving = [:]
            let place = { (unit: CGPoint) in CGPoint(x: rect.minX + unit.x * side, y: rect.minY + unit.y * side) }
            for (name, label) in carried.planets {
                resolve(label.look, in: context)
                leaving[.planet(name)] = .init(centre: place(label.unit), box: label.box, look: label.look)
            }
            for (house, label) in carried.numerals {
                resolve(label.look, in: context)
                leaving[.numeral(house)] = .init(centre: place(label.unit), box: label.box, look: label.look, opacity: label.opacity)
            }
        } else {
            leaving = ends(of: leg.from, frames: leg.source?.size == size ? leg.source : nil, rect: rect, numeral: numeral, glyphSize: glyphSize, in: context)
        }

        var starts: [String: CGPoint] = [:], finals: [String: CGPoint] = [:]
        for move in leg.moves {
            starts[move.planet] = leaving[.planet(move.planet)]?.centre
            finals[move.planet] = opening[.planet(move.planet)]?.centre
        }
        let slots = ChartTravel.convoy(ChartTravel.slots(leg.moves), leg.moves, starts: starts, ends: finals)
        var planets: [ChartScene.Planet] = []
        func lift(_ a: ChartScene.End, _ b: ChartScene.End) -> CGFloat {
            let dx = b.centre.x - a.centre.x, dy = b.centre.y - a.centre.y
            let length = hypot(dx, dy)
            guard length > 0.5 else { return 0 }
            // Half the label's own extent across the way it travels, so two
            // planets passing on opposite sides clear each other.
            let w = max(a.box.width, b.box.width), h = max(a.box.height, b.box.height)
            let across = (abs(dy) * w + abs(dx) * h) / length / 2
            return min(max(across + 2, min(length * 0.16, side * 0.05)), length * 0.6)
        }
        for (index, move) in leg.moves.enumerated() {
            let a = leaving[.planet(move.planet)], b = opening[.planet(move.planet)]
            planets.append(.init(name: move.planet, slot: slots[index], houses: [move.from, move.to], from: a, to: b,
                                 pulses: leg.to.words[move.planet]?.underlined == true,
                                 lift: a.flatMap { a in b.map { lift(a, $0) } } ?? 0))
        }
        // A planet in only one of the charts.
        let moving = Set(leg.moves.map(\.planet))
        for (id, end) in leaving.sorted(by: { "\($0.key)" < "\($1.key)" }) {
            guard case .planet(let name) = id, !moving.contains(name) else { continue }
            let house = leg.carried?.planets[name]?.house ?? leg.from.house(of: name) ?? 0
            planets.append(.init(name: name, slot: 0, houses: [house], from: end, to: nil, pulses: false, lift: 0))
        }
        for (id, end) in opening.sorted(by: { "\($0.key)" < "\($1.key)" }) {
            guard case .planet(let name) = id, !moving.contains(name) else { continue }
            planets.append(.init(name: name, slot: 0, houses: [leg.to.house(of: name) ?? 0], from: nil, to: end, pulses: false, lift: 0))
        }
        let numeralSlots = ChartTravel.numeralSlots(leg.moves)
        let numerals = (1...12).map { house in
            ChartScene.Numeral(house: house, slot: numeralSlots[house], from: leaving[.numeral(house)], to: opening[.numeral(house)])
        }
        return ChartScene(rect: rect, count: leg.moves.count, fades: leg.fades, planets: planets, numerals: numerals)
    }

    /// Every label of one side: where the chart laid it out on screen when it
    /// is known, else where its stacks would, worked out here.
    private func ends(of side: ChartLeg.Side, frames: ChartFrames?, rect: CGRect, numeral: CGFloat, glyphSize: CGFloat,
                      in context: GraphicsContext) -> [ChartLabelID: ChartScene.End] {
        let typeSize = context.environment.dynamicTypeSize
        let scale = max(context.environment.displayScale, 1)
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        var out: [ChartLabelID: ChartScene.End] = [:]
        for house in side.houses {
            let layout = KundliLabels(house, script: .english, side: rect.width, glyphSize: glyphSize, typeSize: typeSize, marks: side.marks)
            let numberLook = ChartLook.numeral("\(house.rashi.number)", lagna: house.isLagna, size: numeral)
            let top = resolve(numberLook, in: context).box
            let looks: [[ChartLook]] = layout.rows.map { row in
                row.compactMap { planet in side.words[planet.name].map { ChartLook.planet($0, full: layout.full, size: layout.size, numeral: numeral) } }
            }
            let sizes = looks.map { row in row.map { resolve($0, in: context).box } }
            if let frames {
                if let r = frames.rects[.numeral(house.number)] { out[.numeral(house.number)] = .init(centre: r.centre, box: r.size, look: numberLook) }
                for (row, rowLooks) in zip(layout.rows, looks) {
                    for (planet, look) in zip(row, rowLooks) {
                        if let r = frames.rects[.planet(planet.name)] { out[.planet(planet.name)] = .init(centre: r.centre, box: r.size, look: look) }
                    }
                }
                if out[.numeral(house.number)] != nil { continue }
            }
            // As the stacks lay it out: the house's stack centred on its
            // anchor, each row centred in it, every frame on the pixel grid.
            let base = KundliGeometry.labelAnchor(house: house.number)
            let anchor = CGPoint(x: rect.minX + base.x * rect.width + layout.offset.width,
                                 y: rect.minY + base.y * rect.height + layout.offset.height)
            let heights = sizes.map { $0.map(\.height).max() ?? 0 }
            let widths = zip(layout.rows, sizes).map { row, boxes in
                boxes.map(\.width).reduce(0, +) + layout.spacing(row) * CGFloat(row.count - 1)
            }
            let width = max(top.width, widths.max() ?? 0)
            let height = top.height + (heights.isEmpty ? 0 : 2 + heights.reduce(0, +) + CGFloat(heights.count - 1))
            let left = snap(anchor.x - width / 2), stackTop = snap(anchor.y - height / 2)
            let numberCorner = CGPoint(x: snap(left + (width - top.width) / 2), y: stackTop)
            out[.numeral(house.number)] = .init(centre: CGPoint(x: numberCorner.x + top.width / 2, y: numberCorner.y + top.height / 2),
                                                box: top, look: numberLook)
            var y = stackTop + top.height + 2
            for (index, row) in layout.rows.enumerated() {
                let gap = layout.spacing(row)
                var x = snap(left + (width - widths[index]) / 2)
                for ((planet, box), look) in zip(zip(row, sizes[index]), looks[index]) {
                    let corner = CGPoint(x: snap(x), y: snap(y + (heights[index] - box.height) / 2))
                    out[.planet(planet.name)] = .init(centre: CGPoint(x: corner.x + box.width / 2, y: corner.y + box.height / 2), box: box, look: look)
                    x += box.width + gap
                }
                y += heights[index] + 1
            }
        }
        return out
    }
}

extension EnvironmentValues {
    /// While planets travel over a chart, its own labels (planets and sign
    /// numbers) are not drawn. They keep their places, so nothing else on the
    /// chart moves.
    @Entry var chartLabelsHidden = false
}

/// Seen label places, by chart, so a travel can leave from where the chart
/// being left really stood.
private final class ChartFramesSeen {
    private var byKey: [String: ChartFrames] = [:]
    private var order: [String] = []

    func keep(_ frames: ChartFrames, for key: String) {
        guard !frames.rects.isEmpty else { return }
        if byKey[key] == nil { order.append(key) }
        byKey[key] = frames
        while order.count > 4 { byKey[order.removeFirst()] = nil }
    }

    func frames(for key: String) -> ChartFrames? { byKey[key] }
}

extension View {
    /// The chart with its labels hidden and one frame of `leg` drawn over it,
    /// at `t` seconds, as the travel host lays them. For pictures and tests.
    func travelFrame(_ leg: ChartLeg, at t: Double, glyphSize: CGFloat, numeralSize: CGFloat) -> some View {
        environment(\.chartLabelsHidden, true)
            .overlayPreferenceValue(ChartLabelAnchors.self) { anchors in
                GeometryReader { proxy in
                    let frames = ChartFrames(size: proxy.size, rects: anchors.mapValues { proxy[$0] })
                    Canvas { context, size in
                        ChartTravel.draw(leg, destination: frames, glyphSize: glyphSize, numeralSize: numeralSize, in: context, size: size, at: t)
                    }
                }
            }
    }
}

/// A diamond chart that plays the travel when the person switches the chart
/// it shows, or, given `from`, when it first appears. At rest it is `content`
/// and nothing else.
struct ChartTravelHost<Content: View>: View {
    let target: ChartStop
    /// Played from when the chart first appears: a pushed screen's birth
    /// chart, or the chart a step left.
    var from: ChartStop? = nil
    /// How long a first-appear travel waits: a push's length, or nothing.
    var appearDelay: Double = 0
    /// Counts the person's own switches. A new chart with no new switch (one
    /// that loaded, or another person's) is not a travel.
    var switches: Int = 0
    /// False where the chart is about to draw itself for the first time.
    var enabled = true
    let script: NameScript
    @ViewBuilder let content: () -> Content

    @State private var leg: ChartLeg?
    @State private var start: Date?
    /// The chart last settled on, which the next travel leaves.
    @State private var last: ChartStop?
    @State private var lastSwitches: Int
    @State private var run: Task<Void, Never>?
    @State private var seen = ChartFramesSeen()
    @Environment(\.pageIsShowing) private var pageIsShowing
    @Environment(\.chartZoom) private var zoom
    @ScaledMetric(relativeTo: .footnote) private var glyphSize: CGFloat = 15
    @ScaledMetric(relativeTo: .caption2) private var numeralSize: CGFloat = 11

    init(target: ChartStop, from: ChartStop? = nil, appearDelay: Double = 0, switches: Int = 0, enabled: Bool = true,
         script: NameScript, @ViewBuilder content: @escaping () -> Content) {
        self.target = target
        self.from = from
        self.appearDelay = appearDelay
        self.switches = switches
        self.enabled = enabled
        self.script = script
        self.content = content
        _lastSwitches = State(initialValue: switches)
    }

    /// Hidden from the update a new chart arrives in, before the travel is
    /// set going, so its labels never flash in their new places. The same
    /// rule as the travel itself.
    private var hidesLabels: Bool {
        if leg != nil { return true }
        guard enabled else { return false }
        if let last {
            return ChartTravel.shouldTravel(from: last, to: target, chosen: switches != lastSwitches,
                                            pageShowing: pageIsShowing, sourceShown: last.wasShown)
        }
        guard let from else { return false }
        return ChartTravel.shouldTravel(from: from, to: target, chosen: true, pageShowing: pageIsShowing, sourceShown: from.wasShown)
    }

    var body: some View {
        content()
            .environment(\.chartLabelsHidden, hidesLabels)
            .overlayPreferenceValue(ChartLabelAnchors.self) { anchors in
                GeometryReader { proxy in
                    let frames = ChartFrames(size: proxy.size, rects: anchors.mapValues { proxy[$0] })
                    let key = target.key
                    ZStack {
                        Color.clear
                            .onChange(of: frames, initial: true) { _, now in seen.keep(now, for: key) }
                        if let leg, let start {
                            let glyphSize = glyphSize, numeralSize = numeralSize
                            InkCanvas(start: start) { context, size, t in
                                ChartTravel.draw(leg, destination: frames, glyphSize: glyphSize, numeralSize: numeralSize,
                                                 in: context, size: size, at: t)
                            }
                        }
                    }
                }
            }
            .onAppear {
                // Back on a screen already seen: the chart is where it was left.
                let first = last == nil
                last = target
                guard first, enabled, let from else { return }
                if ChartTravel.shouldTravel(from: from, to: target, chosen: true, pageShowing: pageIsShowing, sourceShown: from.wasShown) {
                    travel(from: from, delay: appearDelay)
                }
            }
            .onChange(of: target) { _, _ in
                let chosen = switches != lastSwitches
                lastSwitches = switches
                let leaving = last
                last = target
                if enabled, let leaving, ChartTravel.shouldTravel(from: leaving, to: target, chosen: chosen,
                                                                   pageShowing: pageIsShowing, sourceShown: leaving.wasShown) {
                    travel(from: leaving, delay: 0)
                } else {
                    finish()
                }
            }
            .onChange(of: switches) { _, now in
                // A switch to the chart already shown.
                if last == target { lastSwitches = now }
            }
            .onChange(of: pageIsShowing) { _, showing in
                if !showing { finish() }
            }
            .onDisappear(perform: finish)
    }

    /// From `leaving` to the chart shown now. A travel already playing gives
    /// way: the new one leaves from where it had drawn each label.
    private func travel(from leaving: ChartStop, delay: Double) {
        let fades = Theme.reducesMotion
        let leg: ChartLeg
        if let playing = self.leg, let start {
            leg = ChartLeg(interrupting: playing, at: Date.now.timeIntervalSince(start), to: target, script: script, fades: fades)
        } else {
            leg = ChartLeg(from: leaving, to: target, script: script, fades: fades, source: seen.frames(for: leaving.key))
        }
        run?.cancel()
        // A zoomed chart comes back to rest first, and the travel plays at rest.
        let wait = delay + (zoom?.resetToRest() ?? 0)
        // In at full strength, even when the switch that started it animates.
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) {
            self.leg = leg
            start = .now.addingTimeInterval(wait)
        }
        run = Task {
            try? await Task.sleep(for: .seconds(wait + leg.settles))
            guard !Task.isCancelled else { return }
            // As the reveal does: a light tap as it settles, never under
            // Reduce Motion, and never when nothing moved.
            if leg.tapsOnSettle { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            try? await Task.sleep(for: .seconds(max(leg.length - leg.settles, 0)))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        run?.cancel()
        run = nil
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) {
            leg = nil
            start = nil
        }
    }
}

private extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }
    func mixed(with other: CGPoint, _ t: Double) -> CGPoint {
        CGPoint(x: Ink.mix(x, other.x, t), y: Ink.mix(y, other.y, t))
    }
}

private extension CGRect {
    var centre: CGPoint { CGPoint(x: midX, y: midY) }
}
