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

    /// Two planets whose ways would meet while moving fast would have to
    /// shove each other aside in a frame or two. Instead the order is
    /// adjusted before the leg starts: one of a meeting pair sets off a beat
    /// later or earlier, whichever most shortens the time any two labels
    /// spend touching, and only while that keeps every planet coming into a
    /// house no earlier than those leaving it, a pair trading houses starting
    /// together, and no slot past the last. What is left, the nudges handle.
    static func wait(_ slots: [Int], _ moves: [ChartMove], from: [ChartLabelID: ChartScene.End], to: [ChartLabelID: ChartScene.End],
                     lifts: [CGFloat], within square: CGRect) -> (slots: [Int], lifts: [CGFloat]) {
        let count = moves.count
        guard count > 1 else { return (slots, lifts) }
        let ends = moves.map { move -> (ChartScene.End, ChartScene.End)? in
            guard let a = from[.planet(move.planet)], let b = to[.planet(move.planet)] else { return nil }
            return (a, b)
        }
        // Eased progress for every slot at every sample, worked out once.
        let sample = 1.0 / 120
        let samples = Int(lands(count - 1, count: count) / sample) + 1
        let eased = (0..<count).map { slot in (1...samples).map { progress(of: slot, count: count, at: Double($0) * sample) } }
        let grow = makeWayRamp / 2
        // A planet that keeps its place is never in anyone's way as it moves.
        let travels = ends.map { $0.map { $0.0.centre.distance(to: $0.1.centre) > 0.01 } ?? false }
        /// Samples in which two labels, one of them moving, are within a
        /// nudge's reach of each other (and which planets those were), and
        /// any sample with a label out of the chart counted heavily. Stops
        /// counting once past `bound`.
        func touching(_ slots: [Int], _ lifts: [CGFloat], bound: Int = .max) -> (time: Int, who: Set<Int>) {
            let last = Int(lands(slots.max() ?? 0, count: count) / sample)
            var time = 0, who = Set<Int>()
            var rects = [CGRect?](repeating: nil, count: count), moving = [Bool](repeating: false, count: count)
            for k in 0..<min(last, samples) {
                for index in 0..<count {
                    guard let (a, b) = ends[index] else { continue }
                    let p = eased[slots[index]][k]
                    let c = path(from: a.centre, to: b.centre, progress: p, lift: lifts[index])
                    let box = (p < 0.5 ? a : b).box
                    let rect = CGRect(x: c.x - box.width / 2 - grow, y: c.y - box.height / 2 - grow,
                                      width: box.width + 2 * grow, height: box.height + 2 * grow)
                    rects[index] = rect
                    moving[index] = travels[index] && p > 0 && p < 1
                    if !square.contains(rect.insetBy(dx: grow, dy: grow)) { time += 1000; who.insert(index) }
                }
                for i in 0..<count {
                    guard let ri = rects[i] else { continue }
                    for j in (i + 1)..<count {
                        guard let rj = rects[j], moving[i] || moving[j], ri.intersects(rj) else { continue }
                        time += 1
                        who.insert(i)
                        who.insert(j)
                    }
                }
                if time >= bound { return (time, who) }
            }
            return (time, who)
        }
        func valid(_ s: [Int]) -> Bool {
            guard s.allSatisfy({ $0 >= 0 && $0 <= count - 1 }) else { return false }
            for (r, resident) in moves.enumerated() {
                for (a, arrival) in moves.enumerated() where a != r && !arrival.stays && arrival.to == resident.from && s[a] < s[r] {
                    return false
                }
                for (o, other) in moves.enumerated() where o != r && other.from == resident.to && other.to == resident.from
                    && !resident.stays && s[o] != s[r] {
                    return false
                }
            }
            return true
        }
        /// `index` moved by `step`, and whoever must follow it.
        func shifted(_ s: [Int], _ index: Int, _ step: Int) -> [Int] {
            var out = s
            out[index] += step
            var changed = true
            var rounds = 0
            while changed, rounds < count * count {
                changed = false
                rounds += 1
                for (r, resident) in moves.enumerated() {
                    for (a, arrival) in moves.enumerated() where a != r && !arrival.stays && arrival.to == resident.from && out[a] < out[r] {
                        // Later: the visitor waits too. Earlier: the resident goes sooner.
                        if step > 0 { out[a] = out[r] } else { out[r] = out[a] }
                        changed = true
                    }
                    for (o, other) in moves.enumerated() where o != r && !resident.stays && other.from == resident.to
                        && other.to == resident.from && out[o] != out[r] {
                        let both = step > 0 ? max(out[o], out[r]) : min(out[o], out[r])
                        out[o] = both
                        out[r] = both
                        changed = true
                    }
                }
            }
            return out
        }
        var best = slots, bent = lifts
        var score = touching(best, bent)
        for _ in 0..<12 {
            guard score.time > 0 else { break }
            var found: ([Int], [CGFloat], (time: Int, who: Set<Int>))?
            func consider(_ next: [Int], _ curve: [CGFloat]) {
                #if DEBUG
                tally.candidates += 1
                #endif
                let s = touching(next, curve, bound: found?.2.time ?? score.time)
                if s.time < (found?.2.time ?? score.time) { found = (next, curve, s) }
            }
            for index in score.who.sorted() {
                for step in [1, -1, 2, -2, 3, -3] {
                    let next = shifted(best, index, step)
                    guard next != best, valid(next) else { continue }
                    consider(next, bent)
                }
                // Its own arc to the other side, flatter, or bent further, never
                // more than 1.8 times its own.
                for factor: CGFloat in [1, -1, 0.5, -0.5, 1.8, -1.8] where lifts[index] != 0 && bent[index] != lifts[index] * factor {
                    var curve = bent
                    curve[index] = lifts[index] * factor
                    consider(best, curve)
                }
            }
            guard let found else { break }
            best = found.0
            bent = found.1
            score = found.2
        }
        return (best, bent)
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
        /// A planet's place in the scene's list.
        var planet = -1

        /// Where it would be with no planet stepping aside for another.
        var path = CGPoint.zero
        /// Where its marks start, from its centre, when the chart said.
        var mark: CGPoint?

        var isPlanet: Bool { if case .planet = id { true } else { false } }
        #if DEBUG
        /// A planet's name: a test hook.
        var name: String { if case .planet(let name) = id { name } else { "" } }
        #endif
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
        #if DEBUG
        tally.frames += 1
        #endif
        let count = max(scene.count, 1)
        let out = 1 - Ink.easeInOut(Ink.phase(t, 0, fade / 2))
        let into = Ink.easeInOut(Ink.phase(t, fade / 2, fade))
        // A carried fade or pulse eases back to the chart's own.
        let recover = Ink.easeOut(Ink.phase(t, 0, 0.1))
        var items: [Item] = []

        func ends(_ id: ChartLabelID, _ a: ChartScene.End, _ b: ChartScene.End, from: Double, to: Double, houses: Set<Int>) {
            if from > 0 { items.append(Item(id: id, end: .from, look: a.look, centre: a.centre, box: a.box, opacity: from, atRest: true, houses: houses)) }
            if to > 0 { items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: to, atRest: true, houses: houses)) }
        }

        for (index, planet) in scene.planets.enumerated() {
            let id = ChartLabelID.planet(planet.name)
            let first = items.count
            switch (planet.from, planet.to) {
            case let (a?, b?):
                if a.look == b.look, a.centre.distance(to: b.centre) < 0.01, a.plain {
                    items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: 1, unchanged: true, atRest: true, houses: planet.houses))
                } else if scene.fades {
                    ends(id, a, b, from: out * a.opacity, to: into, houses: planet.houses)
                } else {
                    let p = progress(of: planet.slot, count: count, at: t)
                    let here = path(from: a.centre, to: b.centre, progress: p, lift: planet.lift)
                    // The planet keeps its old form until halfway, where it moves fastest.
                    let end = p < 0.5 ? a : b
                    let landed = lands(planet.slot, count: count)
                    let beat = planet.pulses ? sin(Ink.phase(t, landed, landed + pulse) * .pi) : 0
                    let carried = Ink.mix(a.scale, 1, recover)
                    items.append(Item(id: id, end: p < 0.5 ? .from : .to, look: end.look, centre: here, box: end.box,
                                      opacity: Ink.mix(a.opacity, 1, recover), scale: carried * (1 + 0.14 * beat),
                                      atRest: (p == 0 && a.still) || p == 1, houses: planet.houses))
                }
            case let (a?, nil):
                let shown = scene.fades ? out : 1 - Ink.easeInOut(Ink.phase(t, 0, fadeOne))
                if shown > 0 {
                    items.append(Item(id: id, end: .from, look: a.look, centre: a.centre, box: a.box, opacity: shown * a.opacity,
                                      scale: Ink.mix(a.scale, 1, recover), atRest: true, houses: planet.houses))
                }
            case let (nil, b?):
                let shown = scene.fades ? into : Ink.easeInOut(Ink.phase(t, duration - fadeOne, duration))
                if shown > 0 { items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: shown, atRest: true, houses: planet.houses)) }
            case (nil, nil):
                break
            }
            for k in first..<items.count {
                items[k].planet = index
                items[k].path = items[k].centre
                items[k].mark = (items[k].end == .from ? planet.from : planet.to)?.mark
            }
        }

        if !scene.fades {
            if scene.nudges.isEmpty {
                makeWay(&items, scene)
            } else {
                // From the table: between two of its steps, the line between them.
                let k = max(t, 0) / ChartScene.nudgeStep
                let low = Int(k.rounded(.down)), mix = CGFloat(k - Double(low))
                for index in items.indices where !items[index].atRest {
                    let table = scene.nudges[items[index].planet]
                    guard !table.isEmpty else { continue }
                    let a = table[min(low, table.count - 1)], b = table[min(low + 1, table.count - 1)]
                    items[index].centre = items[index].centre + CGPoint(x: a.x + (b.x - a.x) * mix, y: a.y + (b.y - a.y) * mix)
                }
            }
            // Every label in flight is drawn inside the chart's square: brought
            // in before any are parted, so two caught past one edge are parted
            // inside it, and once more after.
            func clamp() {
                for i in items.indices where !items[i].atRest {
                    let r = items[i].rect, square = scene.rect
                    items[i].centre.x += max(square.minX - r.minX, 0) + min(square.maxX - r.maxX, 0)
                    items[i].centre.y += max(square.minY - r.minY, 0) + min(square.maxY - r.maxY, 0)
                }
            }
            clamp()
            if !scene.nudges.isEmpty {
                separate(&items, scene)
                clamp()
            }
        }

        // A sign number gives way while a label in flight passes over it. A
        // label at rest (at its start, at home, unchanged, or fading where it
        // stands) never dims one: the weight is the label's distance from the
        // nearer end of its way, so it rises from 0 and comes back to 0.
        let movers: [(rect: CGRect, weight: CGFloat)] = scene.fades ? [] : items.compactMap { item in
            guard !item.atRest, !item.unchanged, let a = scene.planets[item.planet].from, let b = scene.planets[item.planet].to else { return nil }
            let near = a.still ? min(item.centre.distance(to: a.centre), item.centre.distance(to: b.centre)) : item.centre.distance(to: b.centre)
            let weight = min(near / 2, 1) * CGFloat(item.opacity)
            return weight > 0 ? (item.rect, weight) : nil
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

        // The twelve sign numbers are one ring, on one clock, the leg's own:
        // the old numbers go together over its first 25%, slow then quick, and
        // the new come together over 25% to 50%, quick then slow, so no sign
        // shows twice and the ring is blank only for a moment. A number that
        // keeps its sign and moves goes on the same clock.
        let u = t / max(scene.settles, 0.05)
        let gone = Ink.easeOut(1 - Ink.phase(u, 0, 0.25))
        let come = Ink.easeOut(Ink.phase(u, 0.25, 0.5))
        let moved = ease(Ink.phase(u, 0, 0.5))
        for numeral in scene.numerals {
            let id = ChartLabelID.numeral(numeral.house)
            guard let a = numeral.from, let b = numeral.to else {
                if let b = numeral.to { items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: 1, atRest: true)) }
                continue
            }
            if a.look == b.look, a.centre.distance(to: b.centre) < 0.01, a.plain {
                items.append(Item(id: id, end: .to, look: b.look, centre: b.centre, box: b.box, opacity: 1, unchanged: true, atRest: true))
            } else if scene.fades {
                ends(id, a, b, from: out * a.opacity, to: into, houses: [numeral.house])
            } else if a.look == b.look {
                items.append(Item(id: id, end: u < 0.25 ? .from : .to, look: b.look, centre: a.centre.mixed(with: b.centre, moved), box: b.box,
                                  opacity: Ink.mix(a.opacity, 1, moved), atRest: moved == 0 || moved == 1, houses: [numeral.house]))
            } else {
                ends(id, a, b, from: gone * a.opacity, to: come, houses: [numeral.house])
            }
        }
        if ducks { for index in planetCount..<items.count { items[index] = giving(items[index]) } }
        return items.filter { $0.opacity > 0 }
    }

    /// Planets in flight step aside for one another. Each pair that comes
    /// close parts one fixed way for the whole leg (see `asides`), and by an
    /// amount that grows from nothing as they near, so a nudge never jumps:
    /// by the time the labels would touch it is the full amount that keeps
    /// them apart. The one farther from both ends of its way gives way more.
    /// A label at rest never moves.
    private static func makeWay(_ items: inout [Item], _ scene: ChartScene) {
        func free(_ item: Item) -> CGFloat {
            guard !item.atRest, !item.unchanged, let a = scene.planets[item.planet].from, let b = scene.planets[item.planet].to else { return 0 }
            return a.still ? min(item.centre.distance(to: a.centre), item.centre.distance(to: b.centre)) : item.centre.distance(to: b.centre)
        }
        let planets = items.indices.filter { items[$0].isPlanet && items[$0].opacity > 0 }
        let ramp = makeWayRamp
        for _ in 0..<8 {
            var moved = false
            for (n, i) in planets.enumerated() {
                for j in planets[(n + 1)...] {
                    guard let aside = scene.aside(items[i].planet, items[j].planet) else { continue }
                    let farI = free(items[i]), farJ = free(items[j])
                    guard farI + farJ > 0.01 else { continue }
                    // Overlap of the rects grown by half the ramp each side.
                    let a = items[i].rect.insetBy(dx: -ramp / 2, dy: -ramp / 2), b = items[j].rect.insetBy(dx: -ramp / 2, dy: -ramp / 2)
                    guard a.intersects(b) else { continue }
                    let near = a.intersection(b)
                    let across = aside.vertical ? near.width : near.height
                    // The pair's sign is for the one listed first.
                    let sign = aside.sign * (items[i].planet < items[j].planet ? 1 : -1)
                    let apart = aside.vertical ? items[i].centre.y - items[j].centre.y : items[i].centre.x - items[j].centre.x
                    let reach = aside.vertical ? (items[i].rect.height + items[j].rect.height) / 2
                                               : (items[i].rect.width + items[j].rect.width) / 2
                    // Enough to stand apart on their side, 1 point above and
                    // below, 3 side by side, coming in from nothing as they near across.
                    let needed = max(reach + (aside.vertical ? 1 : 3) - apart * sign, 0) * min(across / ramp, 1)
                    guard needed > 0.001 else { continue }
                    let shareI = farI / (farI + farJ)
                    let push = CGPoint(x: aside.vertical ? 0 : sign * needed, y: aside.vertical ? sign * needed : 0)
                    items[i].centre = items[i].centre + CGPoint(x: push.x * shareI, y: push.y * shareI)
                    items[j].centre = items[j].centre - CGPoint(x: push.x * (1 - shareI), y: push.y * (1 - shareI))
                    moved = true
                }
            }
            if !moved { break }
        }
    }

    /// A last resort, for what the gentle nudge could not keep apart (an
    /// interrupted leg can catch two labels already close): two labels that
    /// truly overlap are parted by just enough, the shorter way, the one
    /// farther from home moving more. On a leg the nudge keeps apart it
    /// does nothing.
    private static func separate(_ items: inout [Item], _ scene: ChartScene) {
        func free(_ item: Item) -> CGFloat {
            guard !item.atRest, !item.unchanged, let b = scene.planets[item.planet].to else { return 0 }
            return item.centre.distance(to: b.centre)
        }
        let planets = items.indices.filter { items[$0].isPlanet && items[$0].opacity > 0.05 }
        for _ in 0..<6 {
            var moved = false
            for (n, i) in planets.enumerated() {
                for j in planets[(n + 1)...] {
                    let a = items[i].rect.insetBy(dx: 0.25, dy: 0.25), b = items[j].rect.insetBy(dx: 0.25, dy: 0.25)
                    guard a.intersects(b) else { continue }
                    let farI = free(items[i]), farJ = free(items[j])
                    guard farI + farJ > 0.01 else { continue }
                    let overlap = a.intersection(b)
                    let dx = items[i].centre.x - items[j].centre.x, dy = items[i].centre.y - items[j].centre.y
                    let push = overlap.width < overlap.height
                        ? CGPoint(x: (dx < 0 ? -1 : 1) * overlap.width, y: 0)
                        : CGPoint(x: 0, y: (dy < 0 ? -1 : 1) * overlap.height)
                    let share = farI / (farI + farJ)
                    items[i].centre = items[i].centre + CGPoint(x: push.x * share, y: push.y * share)
                    items[j].centre = items[j].centre - CGPoint(x: push.x * (1 - share), y: push.y * (1 - share))
                    moved = true
                }
            }
            if !moved { break }
        }
    }

    /// The most a nudge changes in a second: just under 3 points a frame at 120 frames.
    static let nudgeRate: CGFloat = 358

    /// Every planet's nudge on a fine clock. It is what `makeWay` asks for,
    /// made gentle: each side of each axis is the least that is at least what
    /// is asked at every moment and changes no faster than `nudgeRate`, so
    /// a nudge starts growing just before it is needed and lets go after.
    /// It is held to nothing while the planet is at rest, at its start or
    /// at home, and grows from there no faster than the same rate.
    static func nudges(_ scene: ChartScene) -> [[CGPoint]] {
        let travels = scene.planets.map { $0.from != nil && $0.to != nil }
        let most = nudgeRate * CGFloat(ChartScene.nudgeStep)
        let steps = Int((scene.length + 0.05) / ChartScene.nudgeStep) + 2
        var asked = [[CGPoint]](repeating: [CGPoint](repeating: .zero, count: steps), count: travels.count)
        var resting = [[Bool]](repeating: [Bool](repeating: true, count: steps), count: travels.count)
        // Every label starts where it stood, an interrupted one included.
        for k in 1..<steps {
            // `frame` nudges with `makeWay` while the scene has no table yet.
            for item in frame(scene, at: Double(k) * ChartScene.nudgeStep, ducks: false) where item.isPlanet && !item.atRest {
                asked[item.planet][k] = item.centre - item.path
                resting[item.planet][k] = false
            }
        }
        /// The least function at least `need` everywhere with slope at most `most`.
        func envelope(_ need: [CGFloat]) -> [CGFloat] {
            var out = need.map { max($0, 0) }
            for k in 1..<out.count { out[k] = max(out[k], out[k - 1] - most) }
            for k in stride(from: out.count - 2, through: 0, by: -1) { out[k] = max(out[k], out[k + 1] - most) }
            return out
        }
        /// How far `most` lets a nudge grow from the nearest moment at rest.
        func room(_ rest: [Bool]) -> [CGFloat] {
            var out = rest.map { $0 ? CGFloat(0) : .greatestFiniteMagnitude }
            for k in 1..<out.count { out[k] = min(out[k], out[k - 1] + most) }
            for k in stride(from: out.count - 2, through: 0, by: -1) { out[k] = min(out[k], out[k + 1] + most) }
            return out
        }
        func table(_ asked: [[CGPoint]]) -> [[CGPoint]] {
            var out = [[CGPoint]](repeating: [], count: travels.count)
            for i in travels.indices where travels[i] {
                let want = asked[i], limit = room(resting[i])
                func axis(_ value: (CGPoint) -> CGFloat) -> [CGFloat] {
                    let up = envelope(want.map(value)), down = envelope(want.map { -value($0) })
                    return (0..<steps).map { k in min(up[k], limit[k]) - min(down[k], limit[k]) }
                }
                let xs = axis(\.x), ys = axis(\.y)
                out[i] = (0..<steps).map { CGPoint(x: xs[$0], y: ys[$0]) }
            }
            return out
        }
        // Where two asks for one planet pull opposite ways near together they
        // can cancel: whatever is still left touching is asked for again on top.
        var made = table(asked)
        for _ in 0..<4 {
            var tried = scene
            tried.nudges = made
            var more = false
            for k in 1..<steps {
                var items = frame(tried, at: Double(k) * ChartScene.nudgeStep, ducks: false)
                let before = items.map(\.centre)
                makeWay(&items, scene)
                for (index, item) in items.enumerated() where item.isPlanet && !item.atRest && travels[item.planet] {
                    let extra = item.centre - before[index]
                    guard hypot(extra.x, extra.y) > 0.01 else { continue }
                    asked[item.planet][k] = asked[item.planet][k] + extra
                    more = true
                }
            }
            if !more { break }
            made = table(asked)
        }
        return made
    }

    /// How far before touching a nudge begins, in points.
    static let makeWayRamp: CGFloat = 6

    // MARK: - Drawing

    /// One frame of `leg` at `t` seconds over a chart laid out as
    /// `destination` reports. The places and the text are worked out on the
    /// first frame and kept; a frame only positions and draws.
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
                layer.draw(marks, at: item.mark ?? CGPoint(x: item.box.width / 2 - resolved.slot + 5, y: corner.y - 3), anchor: .topLeading)
            }
        }
    }
}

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

/// A leg's scene and resolved text, built on its first frame, before its
/// clock starts, and kept for the leg. Only a new chart size or text size
/// ends the leg (`fits`); labels settling into other places do not, and the
/// leg keeps the places it was planned with.
final class ChartTravelCache: @unchecked Sendable {
    struct Resolved {
        let text: GraphicsContext.ResolvedText
        let box: CGSize
        let underlined: Bool
        let marks: GraphicsContext.ResolvedText?
        /// The R's width, where the marks start.
        let slot: CGFloat
    }

    private(set) var scene: ChartScene?
    /// The chart's size and text sizes the scene was built for.
    private(set) var builtFor: (size: CGSize, glyphSize: CGFloat, numeralSize: CGFloat)?
    /// How far past its asked start the scene was ready: the leg's clock starts then.
    private(set) var late = 0.0
    private var timed = false
    /// The time, for the clock: a test hook.
    var now: () -> Date = { .now }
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
        if let scene { return scene }
        let scene = build(leg, destination: destination?.size == size ? destination : nil, glyphSize: glyphSize,
                          numeralSize: numeralSize, in: context, size: size)
        builtFor = (destination?.size ?? size, glyphSize, numeralSize)
        self.scene = scene
        return scene
    }

    /// Whether the chart still has the size and text size the scene was
    /// built for. Where its labels stand is not asked.
    func fits(size: CGSize, glyphSize: CGFloat, numeralSize: CGFloat) -> Bool {
        guard let builtFor else { return true }
        return builtFor.size == size && builtFor.glyphSize == glyphSize && builtFor.numeralSize == numeralSize
    }

    /// The leg's clock, `t` seconds after it was asked to start, held back by
    /// however much of its build ran past that start, so no frame is drawn at
    /// a time spent building. `build` runs on the first call only.
    func clock(_ t: Double, build: () -> Void) -> Double {
        if !timed {
            timed = true
            let before = now()
            build()
            late = max(0, t + now().timeIntervalSince(before))
        }
        return t - late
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
                leaving[.planet(name)] = .init(centre: place(label.unit), box: label.box, look: label.look,
                                               opacity: label.opacity, scale: label.scale, mark: label.mark, still: label.atRest)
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
        let lifts = leg.moves.map { move -> CGFloat in
            guard let a = leaving[.planet(move.planet)], let b = opening[.planet(move.planet)] else { return 0 }
            return lift(a, b)
        }
        // A fading leg moves nothing: no order to search for, nothing to part.
        let (slots, curves) = leg.fades ? (ChartTravel.slots(leg.moves), lifts)
            : ChartTravel.wait(ChartTravel.convoy(ChartTravel.slots(leg.moves), leg.moves, starts: starts, ends: finals),
                               leg.moves, from: leaving, to: opening, lifts: lifts, within: rect)
        for (index, move) in leg.moves.enumerated() {
            let a = leaving[.planet(move.planet)], b = opening[.planet(move.planet)]
            planets.append(.init(name: move.planet, slot: slots[index], houses: [move.from, move.to], from: a, to: b,
                                 pulses: leg.to.words[move.planet]?.underlined == true,
                                 lift: curves[index]))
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
        let numerals = (1...12).map { ChartScene.Numeral(house: $0, from: leaving[.numeral($0)], to: opening[.numeral($0)]) }
        var scene = ChartScene(rect: rect, count: leg.moves.count, fades: leg.fades, planets: planets, numerals: numerals)
        scene.settles = slots.max().map { ChartTravel.lands($0, count: leg.moves.count) } ?? ChartTravel.duration
        scene.length = max(scene.settles, planets.filter(\.pulses).map { ChartTravel.lands($0.slot, count: leg.moves.count) + ChartTravel.pulse }.max() ?? 0,
                           planets.contains { $0.from == nil || $0.to == nil } ? ChartTravel.duration : 0)
        if !leg.fades {
            scene.asides = Self.asides(scene)
            scene.nudges = ChartTravel.nudges(scene)
        }
        return scene
    }

    /// Which way each pair of planets that comes close parts, fixed for the
    /// leg. A pair whose homes are near each other parts the way it will
    /// stand at home; one whose starts are, the way it stood; any other the
    /// way it stands when it first comes within reach, along the way their
    /// paths are not closing.
    private static func asides(_ scene: ChartScene) -> [ChartScene.Aside?] {
        let ramp = ChartTravel.makeWayRamp
        let count = max(scene.count, 1)
        let planets = scene.planets
        func grown(_ centre: CGPoint, _ box: CGSize) -> CGRect {
            CGRect(x: centre.x - box.width / 2 - ramp, y: centre.y - box.height / 2 - ramp,
                   width: box.width + 2 * ramp, height: box.height + 2 * ramp)
        }
        func place(_ planet: ChartScene.Planet, at t: Double) -> (CGPoint, CGSize) {
            guard let a = planet.from, let b = planet.to else {
                let only = (planet.from ?? planet.to)!
                return (only.centre, only.box)
            }
            let p = ChartTravel.progress(of: planet.slot, count: count, at: t)
            return (ChartTravel.path(from: a.centre, to: b.centre, progress: p, lift: planet.lift), (p < 0.5 ? a : b).box)
        }
        func parted(_ d: CGPoint, preferVertical: Bool) -> ChartScene.Aside {
            if preferVertical, abs(d.y) > 0.5 { return .init(vertical: true, sign: d.y > 0 ? 1 : -1) }
            if abs(d.x) > 0.5 { return .init(vertical: false, sign: d.x > 0 ? 1 : -1) }
            return .init(vertical: true, sign: d.y >= 0 ? 1 : -1)
        }
        var out = [ChartScene.Aside?](repeating: nil, count: planets.count * planets.count)
        for n in planets.indices {
            for m in (n + 1)..<planets.count {
                let i = planets[n], j = planets[m]
                var t = 0.0, met: Double?
                while t <= scene.settles {
                    let (ci, bi) = place(i, at: t), (cj, bj) = place(j, at: t)
                    if grown(ci, bi).intersects(grown(cj, bj)) { met = t; break }
                    t += 1.0 / 120
                }
                guard let met else { continue }
                let (hi, hbi) = place(i, at: scene.settles), (hj, hbj) = place(j, at: scene.settles)
                let (si, sbi) = place(i, at: 0), (sj, sbj) = place(j, at: 0)
                let aside: ChartScene.Aside
                if grown(hi, hbi).intersects(grown(hj, hbj)) {
                    // Rows stack up and down; labels in a row stand side by side.
                    aside = parted(hi - hj, preferVertical: true)
                } else if grown(si, sbi).intersects(grown(sj, sbj)) {
                    aside = parted(si - sj, preferVertical: true)
                } else {
                    let (ci, _) = place(i, at: met), (cj, _) = place(j, at: met)
                    let (ni, _) = place(i, at: met + 1.0 / 60), (nj, _) = place(j, at: met + 1.0 / 60)
                    let d = ci - cj, closing = (ni - nj) - d
                    // Part across the way they are closing.
                    aside = parted(d, preferVertical: abs(closing.x) >= abs(closing.y))
                }
                out[n * planets.count + m] = aside
            }
        }
        return out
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
                        if let r = frames.rects[.planet(planet.name)] {
                            let mark = frames.rects[.mark(planet.name)].map { CGPoint(x: $0.minX - r.midX, y: $0.minY - r.midY) }
                            out[.planet(planet.name)] = .init(centre: r.centre, box: r.size, look: look, mark: mark)
                        }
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

private struct KeyedFrames: Equatable {
    let key: String
    let frames: ChartFrames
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
                            // Keyed on the chart too: two charts laid out alike are each kept.
                            .onChange(of: KeyedFrames(key: key, frames: frames), initial: true) { _, now in
                                seen.keep(now.frames, for: now.key)
                                // A new size or text size in mid-leg: the chart stands at rest.
                                if let leg, leg.target.key == now.key,
                                   !leg.cache.fits(size: now.frames.size, glyphSize: glyphSize, numeralSize: numeralSize) { finish() }
                            }
                        if let leg, let start {
                            let glyphSize = glyphSize, numeralSize = numeralSize
                            InkCanvas(start: start) { context, size, asked in
                                // The plan is made before the leg's clock starts.
                                let t = leg.cache.clock(asked) {
                                    _ = leg.cache.scene(for: leg, destination: frames, glyphSize: glyphSize, numeralSize: numeralSize,
                                                        in: context, size: size)
                                }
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
            leg = ChartLeg(interrupting: playing, at: Date.now.timeIntervalSince(start) - playing.cache.late, to: target, script: script, fades: fades)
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
            // The first frame builds the plan, which can start the clock late
            // and find a planet waiting a beat: these grow then.
            var slept = 0.0
            while slept < wait + leg.cache.late + leg.settles - 0.001 {
                let more = wait + leg.cache.late + leg.settles - slept
                try? await Task.sleep(for: .seconds(more))
                guard !Task.isCancelled else { return }
                slept += more
            }
            // As the reveal does: a light tap as it settles, never under
            // Reduce Motion, and never when nothing moved.
            if leg.tapsOnSettle { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            while slept < wait + leg.cache.late + leg.length - 0.001 {
                let more = wait + leg.cache.late + leg.length - slept
                try? await Task.sleep(for: .seconds(more))
                guard !Task.isCancelled else { return }
                slept += more
            }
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
