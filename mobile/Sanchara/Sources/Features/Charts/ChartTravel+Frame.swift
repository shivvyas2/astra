// What is drawn at one moment of a travel: the items, the trails and the sign ring's fade.
import SwiftUI

extension ChartTravel {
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
