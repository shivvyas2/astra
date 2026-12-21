// The travel's schedule: easing, the arc, and when each planet sets off and lands.
import SwiftUI

extension ChartTravel {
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
}
