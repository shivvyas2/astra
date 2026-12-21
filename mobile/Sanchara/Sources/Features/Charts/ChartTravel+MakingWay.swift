// Making way: the pre-leg search, the nudges, and the nudge table.
import SwiftUI

extension ChartTravel {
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

    /// Planets in flight step aside for one another. Each pair that comes
    /// close parts one fixed way for the whole leg (see `asides`), and by an
    /// amount that grows from nothing as they near, so a nudge never jumps:
    /// by the time the labels would touch it is the full amount that keeps
    /// them apart. The one farther from both ends of its way gives way more.
    /// A label at rest never moves.
    static func makeWay(_ items: inout [Item], _ scene: ChartScene) {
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
    static func separate(_ items: inout [Item], _ scene: ChartScene) {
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
}
