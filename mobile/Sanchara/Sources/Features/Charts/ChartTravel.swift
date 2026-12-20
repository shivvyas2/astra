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
/// beat apart. A planet whose house is the same stays where it is; one that
/// keeps its sign (vargottama) pulses once where it lands.
///
/// Everything here is drawn over the chart that is always there, whose own
/// planet labels are hidden while it plays. Purely visual: the chart's frame,
/// houses, taps and VoiceOver are the destination's throughout.
/// See docs/design/2026-12-20-charts-tab.md, Motion.
enum ChartTravel {
    static let duration = 0.6
    static let stagger = 0.04
    /// A vargottama planet's pulse, after it lands.
    static let pulse = 0.24
    /// Under Reduce Motion the labels cross-fade instead, in this long.
    static let fade = 0.3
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

    /// How far planet `index` of `count` has travelled at `t` seconds, 0 to 1,
    /// eased. Each sets off `stagger` after the one before, and the last is
    /// home at `duration`.
    static func progress(of index: Int, count: Int, at t: Double) -> Double {
        let span = max(duration - stagger * Double(max(count - 1, 0)), 0.05)
        let start = Double(index) * stagger
        return ease(Ink.phase(t, start, start + span))
    }

    /// When planet `index` of `count` lands.
    static func lands(_ index: Int, count: Int) -> Double {
        Double(index) * stagger + max(duration - stagger * Double(max(count - 1, 0)), 0.05)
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
        return CGPoint(x: Ink.mix(start.x, end.x, progress), y: Ink.mix(start.y, end.y, progress))
            + bulge(from: start, to: end, at: progress, side: rect.width)
    }

    /// The arc's sideways push: none at either end, most halfway.
    private static func bulge(from start: CGPoint, to end: CGPoint, at progress: Double, side: CGFloat) -> CGPoint {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 0.5 else { return .zero }
        let lift = min(length * 0.16, side * 0.05) * CGFloat(sin(progress * .pi))
        return CGPoint(x: dy / length * lift, y: -dx / length * lift)
    }

    /// The Sudarshan wheel draws itself once per person.
    static func sudarshanKey(for chart: NatalChart) -> String { "sudarshan." + KundliReveal.key(for: chart) }
    /// Ashtakavarga counts up once per person.
    static func ashtakavargaKey(for chart: NatalChart) -> String { "ashtakavarga." + KundliReveal.key(for: chart) }

    // MARK: - Drawing

    /// One frame of `leg` at `t` seconds. Before 0 the planets wait where the
    /// chart being left had them; from the leg's end they sit exactly where
    /// the chart being opened draws them.
    static func draw(_ leg: ChartLeg, glyphSize: CGFloat, numeralSize: CGFloat, in context: GraphicsContext, size: CGSize, at t: Double) {
        let side = min(size.width, size.height)
        let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
        let numeral = min(numeralSize, side * 0.034)
        let fromPlaces = places(leg.from, numeral: numeral, glyphSize: glyphSize, rect: rect, in: context)
        let toPlaces = places(leg.to, numeral: numeral, glyphSize: glyphSize, rect: rect, in: context)
        let count = leg.moves.count

        for (index, move) in leg.moves.enumerated() {
            guard let a = fromPlaces[move.planet], let b = toPlaces[move.planet],
                  let leaving = leg.from.words[move.planet], let opening = leg.to.words[move.planet] else { continue }
            if leg.fades {
                let shown = Ink.easeInOut(Ink.phase(t, 0, fade))
                label(leaving, at: a, numeral: numeral, r: leg.r, opacity: 1 - shown, scale: 1, in: context)
                label(opening, at: b, numeral: numeral, r: leg.r, opacity: shown, scale: 1, in: context)
                continue
            }
            let p = progress(of: index, count: count, at: t)
            let push = point(for: move, progress: p, in: rect) - point(for: move, progress: 0, in: rect).mixed(with: point(for: move, progress: 1, in: rect), p)
            let here = a.centre.mixed(with: b.centre, p) + push
            if !move.stays, p > 0, p < 1 {
                let path = (0...16).map { step -> CGPoint in
                    let u = Double(step) / 16
                    let lift = point(for: move, progress: u, in: rect) - point(for: move, progress: 0, in: rect).mixed(with: point(for: move, progress: 1, in: rect), u)
                    return a.centre.mixed(with: b.centre, u) + lift
                }
                Ink.draw(path, in: context, progress: p, style: .init(
                    color: Theme.fg, opacity: 0.4 * (1 - p), width: 1.3, wobble: 0.8, overshoot: 0,
                    seed: 70 + Double(index) * 5
                ))
            }
            let landed = lands(index, count: count)
            let beat = opening.underlined ? sin(Ink.phase(t, landed, landed + pulse) * .pi) : 0
            // The planet keeps its old form until halfway, where it moves fastest.
            let place = p < 0.5 ? a : b
            label(p < 0.5 ? leaving : opening, at: Place(centre: here, full: place.full, size: place.size),
                  numeral: numeral, r: leg.r, opacity: 1, scale: 1 + 0.14 * beat, in: context)
        }
    }

    /// Where a chart's labels sit, as `KundliChartView.contents` lays them out.
    struct Place {
        var centre: CGPoint
        let full: Bool
        let size: CGFloat
    }

    private static func places(_ side: ChartLeg.Side, numeral: CGFloat, glyphSize: CGFloat, rect: CGRect, in context: GraphicsContext) -> [String: Place] {
        let room = CGSize(width: 400, height: 400)
        let typeSize = context.environment.dynamicTypeSize
        let scale = max(context.environment.displayScale, 1)
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        func measure(_ text: String, _ points: CGFloat, _ weight: Font.Weight) -> CGSize {
            context.resolve(Text(verbatim: text).font(font(points, weight, in: context))).measure(in: room)
        }
        var out: [String: Place] = [:]
        for house in side.houses where !house.planets.isEmpty {
            let layout = KundliLabels(house, script: .english, side: rect.width, glyphSize: glyphSize, typeSize: typeSize, marks: side.marks)
            let base = KundliGeometry.labelAnchor(house: house.number)
            let anchor = CGPoint(x: rect.minX + base.x * rect.width + layout.offset.width,
                                 y: rect.minY + base.y * rect.height + layout.offset.height)
            let top = measure("\(house.rashi.number)", numeral, .medium)
            let sizes: [[CGSize]] = layout.rows.map { row in
                row.map { planet in
                    let words = side.words[planet.name]
                    return measure((layout.full ? words?.full : words?.short) ?? planet.name, layout.size, .semibold)
                }
            }
            let heights = sizes.map { $0.map(\.height).max() ?? 0 }
            let widths = zip(layout.rows, sizes).map { row, boxes in
                boxes.map(\.width).reduce(0, +) + layout.spacing(row) * CGFloat(row.count - 1)
            }
            // As the stacks lay it out: the house's stack centred on its
            // anchor, each row centred in it, every frame on the pixel grid.
            let width = max(top.width, widths.max() ?? 0)
            let height = top.height + 2 + heights.reduce(0, +) + CGFloat(max(heights.count - 1, 0))
            let left = snap(anchor.x - width / 2)
            var y = snap(anchor.y - height / 2) + top.height + 2
            for (index, row) in layout.rows.enumerated() {
                let gap = layout.spacing(row)
                var x = snap(left + (width - widths[index]) / 2)
                for (planet, box) in zip(row, sizes[index]) {
                    let corner = CGPoint(x: snap(x), y: snap(y + (heights[index] - box.height) / 2))
                    out[planet.name] = Place(centre: CGPoint(x: corner.x + box.width / 2, y: corner.y + box.height / 2),
                                             full: layout.full, size: layout.size)
                    x += box.width + gap
                }
                y += heights[index] + 1
            }
        }
        return out
    }

    /// A planet's label as the chart draws it: the name, a rule under it for
    /// vargottama, and its marks in the R's slot at the top trailing corner.
    private static func label(_ words: ChartLeg.Words, at place: Place, numeral: CGFloat, r: String, opacity: Double, scale: CGFloat, in context: GraphicsContext) {
        guard opacity > 0 else { return }
        var layer = context
        layer.opacity = opacity
        layer.translateBy(x: place.centre.x, y: place.centre.y)
        layer.scaleBy(x: scale, y: scale)
        let name = layer.resolve(Text(verbatim: place.full ? words.full : words.short)
            .font(font(place.size, .semibold, in: context))
            .foregroundStyle(Theme.fg))
        let box = name.measure(in: CGSize(width: 400, height: 400))
        layer.draw(name, at: .zero)
        if words.underlined {
            layer.fill(Path(CGRect(x: -box.width / 2, y: box.height / 2, width: box.width, height: 1)), with: .color(Theme.accent))
        }
        guard !words.marks.isEmpty else { return }
        let markFont = font(max(7, numeral - 3), .medium, in: context)
        let slot = layer.resolve(Text(verbatim: r).font(markFont)).measure(in: CGSize(width: 100, height: 100))
        let run = words.marks.reduce(Text(verbatim: "")) { $0 + Text(verbatim: $1.symbol).foregroundStyle($1.tint) }
        layer.draw(run.font(markFont), at: CGPoint(x: box.width / 2 - slot.width + 5, y: -box.height / 2 - 3), anchor: .topLeading)
    }

    private static func font(_ size: CGFloat, _ weight: Font.Weight, in context: GraphicsContext) -> Font {
        BrutFont.scaled(size: size, weight: weight).font(at: context.environment.dynamicTypeSize)
    }
}

/// A diamond chart as a travel stop: the chart, its marks, and a key that
/// changes only when the chart shown does.
struct ChartStop: Equatable {
    let key: String
    let chart: NatalChart
    let marks: [String: [ChartMark]]?

    init(id: ChartID, chart: NatalChart, marks: [String: [ChartMark]]?) {
        key = "\(id)|\(KundliReveal.key(for: chart))"
        self.chart = chart
        self.marks = marks
    }

    static func == (a: ChartStop, b: ChartStop) -> Bool { a.key == b.key }
}

/// One travel, with every word it draws looked up once, when it starts, so
/// a frame does no lookups.
struct ChartLeg {
    struct Words {
        let full: String
        let short: String
        let marks: [(symbol: String, tint: Color)]
        let underlined: Bool
    }

    struct Side {
        let houses: [KundliHouse]
        let marks: [String: [ChartMark]]?
        let words: [String: Words]

        init(_ stop: ChartStop, script: NameScript) {
            houses = stop.chart.houses
            marks = stop.marks
            var words: [String: Words] = [:]
            for planet in stop.chart.planets {
                let list = KundliLabels.marks(of: planet, in: stop.marks)
                words[planet.name] = Words(
                    full: planet.name(in: script),
                    short: planet.chartLabel(in: script),
                    marks: ChartMark.superscriptOrder.filter(list.contains).compactMap { mark in
                        mark.drawnSymbol.map { ($0, mark.tint) }
                    },
                    underlined: stop.marks?[planet.name]?.contains(where: \.underlines) ?? false
                )
            }
            self.words = words
        }
    }

    let moves: [ChartMove]
    let from: Side
    let to: Side
    /// Reduce Motion: a cross-fade where the planets stand.
    let fades: Bool
    /// The R in the app's language: the width of a mark's slot.
    let r: String

    init(from: ChartStop, to: ChartStop, script: NameScript, fades: Bool) {
        moves = ChartTravel.moves(from: from.chart, to: to.chart)
        self.from = Side(from, script: script)
        self.to = Side(to, script: script)
        self.fades = fades
        r = L10n.string("R")
    }

    /// When the overlay can go: every planet home, and any pulse done.
    var length: Double {
        if fades { return ChartTravel.fade }
        let pulses = moves.contains { to.words[$0.planet]?.underlined == true }
        return ChartTravel.duration + (pulses ? ChartTravel.pulse : 0)
    }
}

extension EnvironmentValues {
    /// While planets travel over a chart, its own planet labels are not drawn.
    /// They keep their places, so nothing else on the chart moves.
    @Entry var chartPlanetsHidden = false
}

/// A diamond chart that plays the travel when the chart it shows changes, or,
/// given `from`, when it first appears. At rest it is `content` and nothing else.
struct ChartTravelHost<Content: View>: View {
    let target: ChartStop
    /// Played from when the chart first appears: a pushed screen's birth chart,
    /// or the chart a step left.
    var from: ChartStop? = nil
    /// False where the chart is about to draw itself for the first time.
    var enabled = true
    let script: NameScript
    @ViewBuilder let content: () -> Content

    @State private var leg: ChartLeg?
    @State private var start: Date?
    /// The chart last settled on, which the next travel leaves.
    @State private var last: ChartStop?
    @State private var run: Task<Void, Never>?
    @Environment(\.pageIsShowing) private var pageIsShowing
    @ScaledMetric(relativeTo: .footnote) private var glyphSize: CGFloat = 15
    @ScaledMetric(relativeTo: .caption2) private var numeralSize: CGFloat = 11

    /// Hidden from the update a new chart arrives in, before the travel is
    /// set going, so its labels never flash in their new places.
    private var hidesPlanets: Bool {
        if leg != nil { return true }
        guard enabled else { return false }
        if let last { return last != target }
        return from.map { $0 != target } ?? false
    }

    var body: some View {
        content()
            .environment(\.chartPlanetsHidden, hidesPlanets)
            .overlay {
                if let leg, let start {
                    let glyphSize = glyphSize, numeralSize = numeralSize
                    InkCanvas(start: start) { context, size, t in
                        ChartTravel.draw(leg, glyphSize: glyphSize, numeralSize: numeralSize, in: context, size: size, at: t)
                    }
                }
            }
            .onAppear {
                // Back on a screen already seen: the chart is where it was left.
                let first = last == nil
                last = target
                if first, let from { travel(from: from, delay: ChartTravel.appearDelay) }
            }
            .onChange(of: target) { old, _ in
                let leaving = last ?? old
                last = target
                travel(from: leaving, delay: 0)
            }
            .onChange(of: pageIsShowing) { _, showing in
                if !showing { finish() }
            }
            .onDisappear(perform: finish)
    }

    /// From `leaving` to the chart shown now. A travel already playing gives
    /// way: the new one leaves from the chart that one was going to.
    private func travel(from leaving: ChartStop, delay: Double) {
        guard enabled, leaving != target else { return finish() }
        run?.cancel()
        let fades = Theme.reducesMotion
        let leg = ChartLeg(from: leaving, to: target, script: script, fades: fades)
        // In at full strength, even when the switch that started it animates.
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) {
            self.leg = leg
            start = .now.addingTimeInterval(delay)
        }
        run = Task {
            try? await Task.sleep(for: .seconds(delay + (fades ? leg.length : ChartTravel.duration)))
            guard !Task.isCancelled else { return }
            // As the reveal does: a light tap as it settles, never under Reduce Motion.
            if !fades { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            try? await Task.sleep(for: .seconds(fades ? 0 : leg.length - ChartTravel.duration))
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
    func mixed(with other: CGPoint, _ x: Double) -> CGPoint {
        CGPoint(x: Ink.mix(self.x, other.x, x), y: Ink.mix(y, other.y, x))
    }
}
