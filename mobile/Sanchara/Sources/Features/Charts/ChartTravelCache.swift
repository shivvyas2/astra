// A leg's scene and resolved text, built on its first frame and kept.
import SwiftUI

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
