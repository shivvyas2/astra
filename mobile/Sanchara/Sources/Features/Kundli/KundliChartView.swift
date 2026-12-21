import SwiftUI

/// The North Indian kundli, drawn natively.
///
/// The diagram is the one fixed thing in Vedic chart-reading: a square, its two
/// diagonals, and a diamond joining the midpoints of the sides, cutting the
/// page into twelve houses whose *positions never move*. House 1 is always the
/// kite at the top; the rest run anticlockwise from it. What rotates is the
/// rashi that lands in each house, which is why the lagna is the only input the
/// layout needs.
///
/// Geometry is expressed in a unit square and scaled at draw time, so the same
/// definitions serve the on-screen chart, the share card, and the accessibility
/// descriptions without three sets of magic numbers.
enum KundliGeometry {
    /// The twelve house polygons, anticlockwise from the top kite, in unit
    /// coordinates with y running down (SwiftUI's convention).
    static func polygon(house: Int) -> [CGPoint] {
        // Named vertices, so the table below reads like the drawing.
        let tl = CGPoint(x: 0, y: 0), tr = CGPoint(x: 1, y: 0)
        let bl = CGPoint(x: 0, y: 1), br = CGPoint(x: 1, y: 1)
        let t = CGPoint(x: 0.5, y: 0), r = CGPoint(x: 1, y: 0.5)
        let b = CGPoint(x: 0.5, y: 1), l = CGPoint(x: 0, y: 0.5)
        let c = CGPoint(x: 0.5, y: 0.5)
        // Where each diagonal crosses the inner diamond.
        let tlq = CGPoint(x: 0.25, y: 0.25), trq = CGPoint(x: 0.75, y: 0.25)
        let blq = CGPoint(x: 0.25, y: 0.75), brq = CGPoint(x: 0.75, y: 0.75)

        switch house {
        case 1: return [tlq, t, trq, c]
        case 2: return [tl, t, tlq]
        case 3: return [tl, tlq, l]
        case 4: return [l, tlq, c, blq]
        case 5: return [l, blq, bl]
        case 6: return [bl, blq, b]
        case 7: return [blq, b, brq, c]
        case 8: return [b, brq, br]
        case 9: return [br, brq, r]
        case 10: return [r, trq, c, brq]
        case 11: return [r, trq, tr]
        default: return [tr, trq, t]
        }
    }

    /// Where a house's contents are centred.
    ///
    /// The polygon centroid is right for the four kites. For the eight
    /// triangles it is not quite: a triangle's centroid already sits two-thirds
    /// of the way towards its long outer edge, so a stack of a numeral and a
    /// row of glyphs centred there overhangs the border of the chart — which is
    /// exactly what the first render did, clipping the retrograde marks off
    /// Mercury and half of Jupiter. They are pulled back towards the middle by
    /// a modest fraction, which clears the edge without crowding the diagonals.
    static func labelAnchor(house: Int) -> CGPoint {
        let points = polygon(house: house)
        let centroid = CGPoint(
            x: points.map(\.x).reduce(0, +) / CGFloat(points.count),
            y: points.map(\.y).reduce(0, +) / CGFloat(points.count)
        )
        guard points.count == 3 else { return centroid }
        let centre = CGPoint(x: 0.5, y: 0.5)
        let pullIn: CGFloat = 0.12
        return CGPoint(
            x: centroid.x + (centre.x - centroid.x) * pullIn,
            y: centroid.y + (centre.y - centroid.y) * pullIn
        )
    }

    static func path(house: Int, in rect: CGRect) -> Path {
        var path = Path()
        let points = polygon(house: house).map {
            CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height)
        }
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// The square, its diagonals, and the inner diamond — every line of the chart,
/// as one stroked path.
struct KundliFrame: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let p = { (x: CGFloat, y: CGFloat) in
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        path.addRect(rect)
        path.move(to: p(0, 0)); path.addLine(to: p(1, 1))
        path.move(to: p(1, 0)); path.addLine(to: p(0, 1))
        path.move(to: p(0.5, 0))
        path.addLine(to: p(1, 0.5))
        path.addLine(to: p(0.5, 1))
        path.addLine(to: p(0, 0.5))
        path.closeSubpath()
        return path
    }
}

/// One house, as a tappable region.
private struct HouseRegion: Shape {
    let house: Int
    func path(in rect: CGRect) -> Path { KundliGeometry.path(house: house, in: rect) }
}

// MARK: - Labels

/// How one house writes its planets: full names one to a row where it has
/// room, short forms two to a row where it does not. Shared by the chart and
/// the drawing that becomes it. Mirrors `fitsFullNames` in
/// lib/lookups/chartBlock.ts.
///
/// A second layer (`overlay`, the planets on a chosen day) gets rows of its own
/// under the house's planets and never changes how the house's own names are
/// written. With no marks, no degrees and no overlay, the layout is exactly
/// what it was.
struct KundliLabels {
    let full: Bool
    let rows: [[ChartPlanet]]
    /// The second layer's planets in this house, on rows of their own.
    let overlayRows: [[ChartPlanet]]
    /// The second layer writes full names only in a house with none of its own
    /// planets, and only where they fit.
    let overlayFull: Bool
    let size: CGFloat
    /// Two rows or more in a triangle sit towards its wide outer edge.
    let offset: CGSize
    private let script: NameScript
    /// nil: the chart as it ships, where the R is the retrograde flag alone.
    /// A dictionary, even an empty one: a marked chart.
    private let marks: [String: [ChartMark]]?
    private let showsDegrees: Bool

    /// The houses do not grow with Dynamic Type, so the accessibility sizes
    /// keep the short forms.
    init(
        _ house: KundliHouse, script: NameScript, side: CGFloat, glyphSize: CGFloat, typeSize: DynamicTypeSize,
        marks: [String: [ChartMark]]? = nil, showsDegrees: Bool = false, overlay: [ChartPlanet] = []
    ) {
        let kite = house.number % 3 == 1
        let room = kite ? 4 : 2
        let layer = overlay.filter { $0.house == house.number }
        full = !typeSize.isAccessibilitySize && house.planets.count <= room
        overlayFull = !typeSize.isAccessibilitySize && house.planets.isEmpty && layer.count <= room
        // The house's own planets set the size; a house holding only the
        // second layer takes the size its form calls for.
        let sizedFull = house.planets.isEmpty ? overlayFull : full
        size = min(glyphSize, side * (kite ? (sizedFull ? 0.036 : 0.04) : (sizedFull ? 0.032 : 0.036)))
        let chunk = { (planets: [ChartPlanet], full: Bool) in
            let per = full ? 1 : 2
            return stride(from: 0, to: planets.count, by: per).map { Array(planets[$0..<min($0 + per, planets.count)]) }
        }
        rows = chunk(house.planets, full)
        overlayRows = chunk(layer, overlayFull)
        self.script = script
        self.marks = marks
        self.showsDegrees = showsDegrees
        let anchor = KundliGeometry.labelAnchor(house: house.number)
        let out = !kite && rows.count + overlayRows.count > 1
        let push = { (v: CGFloat, by: CGFloat) -> CGFloat in !out ? 0 : v < 0.2 ? -by * side : v > 0.8 ? by * side : 0 }
        offset = CGSize(width: push(anchor.x, 0.022), height: push(anchor.y, 0.038))
    }

    func text(_ planet: ChartPlanet) -> String {
        full ? planet.name(in: script) : planet.chartLabel(in: script)
    }

    /// A second-layer planet's name, in the second layer's own form.
    func overlayText(_ planet: ChartPlanet) -> String {
        overlayFull ? planet.name(in: script) : planet.chartLabel(in: script)
    }

    /// Every mark a planet carries here. Unmarked (`marks` nil), that is the
    /// retrograde flag alone, as the chart has always drawn it. Marked, it is
    /// the planet's marks plus its retrograde flag, and Rahu and Ketu are
    /// never retrograde.
    static func marks(of planet: ChartPlanet, in marks: [String: [ChartMark]]?) -> [ChartMark] {
        guard let marks else { return planet.retrograde ? [.retrograde] : [] }
        var list = (marks[planet.name] ?? []).filter { $0 != .retrograde }
        let node = ["Rahu", "Ketu"].contains(planet.name)
        if !node && (planet.retrograde || marks[planet.name]?.contains(.retrograde) == true) { list.append(.retrograde) }
        return list
    }

    /// The marks in the slot at the label's top trailing corner, arrow first.
    func superscriptMarks(_ planet: ChartPlanet) -> [ChartMark] {
        let list = Self.marks(of: planet, in: marks)
        return ChartMark.superscriptOrder.filter(list.contains)
    }

    /// The superscript by symbol: "↑R", "R", or empty.
    func superscript(_ planet: ChartPlanet) -> String {
        superscriptMarks(planet).compactMap(\.symbol).joined()
    }

    /// The superscript as drawn, in the app's language: "↑व" in Hindi.
    func drawnSuperscript(_ planet: ChartPlanet) -> String {
        superscriptMarks(planet).compactMap(\.drawnSymbol).joined()
    }

    /// Vargottama: a rule under the label.
    func underlined(_ planet: ChartPlanet) -> Bool {
        marks?[planet.name]?.contains(where: \.underlines) ?? false
    }

    /// The degree under a name, only one to a row and only when asked.
    func degree(_ planet: ChartPlanet) -> String? {
        full && showsDegrees ? planet.degreeText : nil
    }

    /// The gap between two labels on a row. A mark wider than the lone R
    /// (an arrow, or two marks) gets room to sit in, so it does not touch
    /// the next name; without such a mark the gap is what it always was.
    func spacing(_ row: [ChartPlanet]) -> CGFloat {
        row.dropLast().contains { superscriptMarks($0).count > 1 || superscriptMarks($0).first.map { $0 != .retrograde } == true } ? 10 : 5
    }

    /// A planet of the second layer carries only its own R.
    func overlayRetrograde(_ planet: ChartPlanet) -> Bool {
        planet.retrograde && !["Rahu", "Ketu"].contains(planet.name)
    }
}

// MARK: - The chart

struct KundliChartView: View {
    let chart: NatalChart
    @Binding var selected: KundliHouse?
    /// The names the chart is drawn with.
    var script: NameScript = .english
    /// How much of the drawing shows: 0 while the reveal inks it in, 1 at rest.
    /// The houses stay tappable and readable by VoiceOver throughout.
    var rest: Double = 1
    /// What each planet is marked with, by English name. None: the chart as it ships.
    /// nil (the default) draws the chart as it ships. A dictionary, even an
    /// empty one, draws a marked chart, where Rahu and Ketu never show R.
    var marks: [String: [ChartMark]]? = nil
    /// Degrees under names, where a house writes one name to a row.
    var showsDegrees = false
    /// A second layer, the planets on a chosen day: violet, regular weight, on
    /// rows of their own under each house's planets.
    var overlay: [ChartPlanet] = []

    /// Glyphs stay legible when Dynamic Type grows, but the diagram has fixed
    /// geometry, so the scaling is capped. The full table underneath the chart
    /// carries unbounded Dynamic Type — no one has to read the diagram to get
    /// at the numbers.
    @ScaledMetric(relativeTo: .footnote) private var glyphSize: CGFloat = 15
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption2) private var numeralSize: CGFloat = 11
    /// Planets travelling over the chart draw these labels, and the sign
    /// numbers, themselves.
    @Environment(\.chartLabelsHidden) private var labelsHidden
    /// The second layer's planets glide to their new houses when the sky changes.
    @Namespace private var sky

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let rect = CGRect(x: 0, y: 0, width: side, height: side)

            ZStack {
                ForEach(chart.houses) { house in
                    HouseRegion(house: house.number)
                        .fill(fill(for: house).opacity(rest))
                        .overlay {
                            if house.isLagna || selected?.number == house.number {
                                HouseRegion(house: house.number)
                                    .stroke(stroke(for: house).opacity(rest), lineWidth: selected?.number == house.number ? 1.5 : 1)
                            }
                        }
                        .contentShape(HouseRegion(house: house.number))
                        .onTapGesture { select(house) }
                        .accessibilityElement()
                        .accessibilityLabel(Self.spoken(house, marks: marks, overlay: overlay))
                        .accessibilityHint("Opens this house's details")
                        .accessibilityAddTraits(.isButton)
                }

                KundliFrame()
                    .stroke(Theme.chartLine, lineWidth: Theme.lineWidth)
                    .opacity(rest)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                ForEach(chart.houses) { house in
                    contents(house, side: side)
                        .opacity(rest)
                        .position(
                            x: KundliGeometry.labelAnchor(house: house.number).x * side + labels(house, side: side).offset.width,
                            y: KundliGeometry.labelAnchor(house: house.number).y * side + labels(house, side: side).offset.height
                        )
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: rect.width, height: rect.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(Theme.ease, value: selected?.number)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("North Indian kundli. Twelve houses, lagna \(chart.ascendantRashi.sanskrit) at the top.")
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func select(_ house: KundliHouse) {
        selected = selected?.number == house.number ? nil : house
    }

    /// The lagna is marked, not spotlit.
    ///
    /// The first version gave house 1 a full-strength accent outline, and the
    /// result was a large glowing diamond that read as "this house is selected"
    /// — which is precisely the meaning selection needs for itself. The lagna
    /// now gets a half-strength line, and full accent is kept for the house the
    /// person actually tapped.
    private func stroke(for house: KundliHouse) -> Color {
        selected?.number == house.number ? Theme.accent : Theme.accent.opacity(0.55)
    }

    private func fill(for house: KundliHouse) -> Color {
        if selected?.number == house.number { return Theme.accent.opacity(0.28) }
        if house.isLagna { return Theme.accent.opacity(0.10) }
        // Alternating houses get the faintest wash, so the twelve regions read
        // as distinct areas without twelve visible borders.
        return house.number.isMultiple(of: 2) ? Theme.fg.opacity(0.03) : .clear
    }

    private func labels(_ house: KundliHouse, side: CGFloat) -> KundliLabels {
        KundliLabels(
            house, script: script, side: side, glyphSize: glyphSize, typeSize: typeSize,
            marks: marks, showsDegrees: showsDegrees, overlay: overlay
        )
    }

    /// What VoiceOver reads for a house: the house's own label, with each
    /// planet's marks said in words and the second layer named after it.
    static func spoken(_ house: KundliHouse, marks: [String: [ChartMark]]?, overlay: [ChartPlanet]) -> String {
        let layer = overlay.filter { $0.house == house.number }
        guard marks != nil || !layer.isEmpty else { return house.accessibilityLabel }
        let place = L10n.string("House \(house.number), \(house.rashi.sanskrit), \(house.rashi.english)")
        var sentences = house.planets.map { planet -> String in
            guard let marks else { return planet.spokenDescription }
            // Marked: say what is drawn, so the words and the R agree (the
            // nodes are never called retrograde here).
            let unflagged = ChartPlanet(
                name: planet.name, sign: planet.sign, degree: planet.degree, house: planet.house,
                retrograde: false, nakshatra: planet.nakshatra
            )
            let drawn = KundliLabels.marks(of: planet, in: marks)
            let words = ChartMark.allCases.filter(drawn.contains).map(\.meaning)
            return ([unflagged.spokenDescription] + words).joined(separator: ", ")
        }
        if !layer.isEmpty {
            let names = layer.map { $0.retrograde && !["Rahu", "Ketu"].contains($0.name) ? "\($0.name), \(L10n.string("retrograde"))" : $0.name }
            sentences.append(L10n.string("On the chosen day: \(names.joined(separator: "; "))"))
        }
        guard !sentences.isEmpty else { return L10n.string("\(place). Empty.") }
        return "\(place). \(sentences.joined(separator: ". "))"
    }

    private func contents(_ house: KundliHouse, side: CGFloat) -> some View {
        // Capped by the chart's own size: the houses do not grow with Dynamic
        // Type, so labels that did would spill over the lines and out of the
        // frame. The table under the chart carries the full text sizes.
        let numeral = min(numeralSize, side * 0.034)
        let labels = labels(house, side: side)
        let glides = !labels.overlayRows.isEmpty && !Theme.reducesMotion
        return VStack(spacing: 2) {
            // The rashi numeral is how a kundli is read — it identifies the sign
            // sitting in a fixed house. Set in the text face at medium weight,
            // in step with the rest of the screen's numerals.
            Text("\(house.rashi.number)")
                .font(.scaled(size: numeral, weight: .medium))
                .foregroundStyle(house.isLagna ? Theme.accent : Theme.muted)
                // Where it stands, for a travel to leave from or land on.
                .anchorPreference(key: ChartLabelAnchors.self, value: .bounds) { [.numeral(house.number): $0] }
                .opacity(labelsHidden ? 0 : 1)
                .animation(nil, value: labelsHidden)

            if !labels.rows.isEmpty || !labels.overlayRows.isEmpty {
                VStack(spacing: 1) {
                    ForEach(labels.rows, id: \.first?.id) { row in
                        HStack(spacing: labels.spacing(row)) {
                            ForEach(row) { planet in
                                // Hidden in place: the layout is the same either way.
                                label(planet, labels: labels, numeral: numeral)
                                    .opacity(labelsHidden ? 0 : 1)
                                    // At once, even inside the switch's own animation:
                                    // a label fading under its travelling copy would
                                    // draw it twice.
                                    .animation(nil, value: labelsHidden)
                            }
                        }
                    }
                    ForEach(labels.overlayRows, id: \.first?.id) { row in
                        HStack(spacing: 5) {
                            ForEach(row) { planet in
                                Text(labels.overlayText(planet))
                                    .font(.scaled(size: labels.size, weight: .regular))
                                    .foregroundStyle(Theme.violet)
                                    .overlay(alignment: .topTrailing) {
                                        if labels.overlayRetrograde(planet) {
                                            Text("R")
                                                .font(Self.markFont(numeral))
                                                .foregroundStyle(Theme.violet)
                                                .offset(x: 5, y: -3)
                                        }
                                    }
                                    // Only the place: the name keeps its own size. Under
                                    // Reduce Motion each house is its own, so a planet
                                    // fades out of one and into the next.
                                    .matchedGeometryEffect(id: glides ? planet.name : "\(planet.name)@\(planet.house)",
                                                           in: sky, properties: .position)
                            }
                        }
                    }
                }
            }
        }
        .fixedSize()
    }

    /// The R's face, shared by every superscript on the chart.
    private static func markFont(_ numeral: CGFloat) -> BrutFont {
        .scaled(size: max(7, numeral - 3), weight: .medium)
    }

    /// One of the house's own planets: plain semibold type, its marks in the
    /// slot the R has always used, vargottama as a rule under it, and its
    /// degree under it when asked.
    private func label(_ planet: ChartPlanet, labels: KundliLabels, numeral: CGFloat) -> some View {
        let marks = labels.superscriptMarks(planet)
        let markFont = Self.markFont(numeral)
        return VStack(spacing: 0) {
            Text(labels.text(planet))
                .font(.scaled(size: labels.size, weight: .semibold))
                .foregroundStyle(Theme.fg)
                .anchorPreference(key: ChartLabelAnchors.self, value: .bounds) { [.planet(planet.name): $0] }
                .overlay(alignment: .bottom) {
                    if labels.underlined(planet) {
                        Rectangle()
                            .fill(Theme.accent)
                            .frame(height: 1)
                            .offset(y: 1)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if marks == [.retrograde] {
                        Text("R")
                            .font(markFont)
                            .foregroundStyle(Theme.accent)
                            // Inside the offset, so the place reported is where it is drawn.
                            .anchorPreference(key: ChartLabelAnchors.self, value: .bounds) { [.mark(planet.name): $0] }
                            .offset(x: 5, y: -3)
                    } else if !marks.isEmpty {
                        // Anchored where the R sits, growing to the right, so
                        // "↑R" starts where a lone R would.
                        Text("R")
                            .font(markFont)
                            .hidden()
                            .overlay(alignment: .topLeading) {
                                marks.reduce(Text(verbatim: "")) { run, mark in
                                    run + Text(verbatim: mark.drawnSymbol ?? "").foregroundStyle(mark.tint)
                                }
                                .font(markFont)
                                .fixedSize()
                                .anchorPreference(key: ChartLabelAnchors.self, value: .bounds) { [.mark(planet.name): $0] }
                            }
                            .offset(x: 5, y: -3)
                    }
                }
            if let degree = labels.degree(planet) {
                // Under the name rather than beside it, so a triangle's
                // narrow house still holds it.
                Text(verbatim: degree)
                    .font(.scaled(size: max(7, numeral - 1), weight: .regular))
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}
