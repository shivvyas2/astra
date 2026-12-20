import SwiftUI
import UIKit

extension SudarshanRings {
    /// One ring's twelve houses: 0 the Lagna, 1 the Moon, 2 the Sun.
    func houses(ring: Int) -> [KundliHouse] {
        switch ring {
        case 0: lagna
        case 1: moon
        default: sun
        }
    }
}

/// The wheel's shape: a hub left empty, then three rings, inner to outer,
/// each cut into twelve houses by spokes. House 1 is centred at twelve
/// o'clock and the houses run anticlockwise, as the diamond's do, so three
/// o'clock is house 10 and six o'clock house 7.
///
/// Angles are measured anticlockwise from twelve o'clock, in radians, in a
/// rect whose y runs down.
enum SudarshanGeometry {
    /// The hub's edge and the outer edge of rings 0, 1 and 2, as fractions of
    /// the wheel's radius. The inner ring is the deepest: it is the narrowest
    /// across, so it gets its room along the radius. The hub is kept small;
    /// near the centre a segment is too narrow to hold anything.
    static let edges: [CGFloat] = [0.1, 0.57, 0.8, 1]

    /// One house's arc.
    static let span = CGFloat.pi / 6

    static func centre(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    /// The outer edge, half a line in from the rect so its stroke is not cut.
    static func radius(_ rect: CGRect) -> CGFloat {
        min(rect.width, rect.height) / 2 - Theme.lineWidth / 2
    }

    /// The four edges, in points: hub, then each ring's outer edge.
    static func radii(in rect: CGRect) -> [CGFloat] {
        edges.map { $0 * radius(rect) }
    }

    /// The angle a house is centred on.
    static func angle(house: Int) -> CGFloat { CGFloat(house - 1) * span }

    static func point(angle: CGFloat, radius r: CGFloat, in rect: CGRect) -> CGPoint {
        let c = centre(rect)
        return CGPoint(x: c.x - r * sin(angle), y: c.y - r * cos(angle))
    }

    /// Distance from the centre and angle from twelve o'clock, 0 up to 2π.
    static func polar(_ point: CGPoint, in rect: CGRect) -> (radius: CGFloat, angle: CGFloat) {
        let c = centre(rect)
        let dx = point.x - c.x, dy = point.y - c.y
        var a = atan2(-dx, -dy)
        if a < 0 { a += 2 * .pi }
        return (hypot(dx, dy), a)
    }

    /// Which ring a point is in. An edge between two rings belongs to the
    /// outer one; the hub's edge to the inner ring and the outer edge to the
    /// outer ring. Nil in the hub and outside the wheel.
    static func ring(at point: CGPoint, in rect: CGRect) -> Int? {
        let r = polar(point, in: rect).radius
        let radii = radii(in: rect)
        guard r >= radii[0], r <= radii[3] else { return nil }
        if r < radii[1] { return 0 }
        if r < radii[2] { return 1 }
        return 2
    }

    /// The house a point falls in, in any ring. A spoke belongs to the house
    /// anticlockwise of it. Nil in the hub and outside the wheel.
    static func house(at point: CGPoint, in rect: CGRect) -> Int? {
        guard ring(at: point, in: rect) != nil else { return nil }
        let a = polar(point, in: rect).angle
        return Int(((a + span / 2) / span).rounded(.down)) % 12 + 1
    }

    /// One ring's house: the band between two circles, between two spokes.
    static func segment(ring: Int, house: Int, in rect: CGRect) -> Path {
        let radii = radii(in: rect)
        return sector(from: radii[ring], to: radii[ring + 1], house: house, in: rect)
    }

    /// A house across all three rings, hub to rim: what VoiceOver outlines.
    static func spoke(house: Int, in rect: CGRect) -> Path {
        let radii = radii(in: rect)
        return sector(from: radii[0], to: radii[3], house: house, in: rect)
    }

    /// Where a segment's contents are centred: halfway across the ring, on
    /// the house's centre line.
    static func labelPoint(ring: Int, house: Int, in rect: CGRect) -> CGPoint {
        let radii = radii(in: rect)
        return point(angle: angle(house: house), radius: (radii[ring] + radii[ring + 1]) / 2, in: rect)
    }

    /// The segment drawn `inset` points in from every one of its edges, so a
    /// stroke along it never lies on a line the segment shares: one width
    /// all round. The straight sides run parallel to the spokes.
    static func outline(ring: Int, house: Int, inset: CGFloat, in rect: CGRect) -> Path {
        let radii = radii(in: rect)
        let inner = radii[ring] + inset, outer = radii[ring + 1] - inset
        let mid = angle(house: house)
        let innerHalf = span / 2 - asin(min(1, inset / inner))
        let outerHalf = span / 2 - asin(min(1, inset / outer))
        return closed(arc(radius: outer, from: mid - outerHalf, to: mid + outerHalf, in: rect)
                      + arc(radius: inner, from: mid + innerHalf, to: mid - innerHalf, in: rect))
    }

    /// True when every point of `box` is inside the segment, at least
    /// `padding` from each of its four edges.
    static func holds(_ box: CGRect, ring: Int, house: Int, padding: CGFloat, in rect: CGRect) -> Bool {
        let radii = radii(in: rect)
        let c = centre(rect)
        let corners = [
            CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY),
        ]
        // The outer circle and the two spokes bound convex regions: the
        // corners settle them.
        let mid = angle(house: house)
        let first = direction(mid - span / 2), last = direction(mid + span / 2)
        for corner in corners {
            let v = CGPoint(x: corner.x - c.x, y: corner.y - c.y)
            if hypot(v.x, v.y) > radii[ring + 1] - padding { return false }
            if -cross(first, v) < padding || cross(last, v) < padding { return false }
        }
        // The inner circle bulges into the band: the box's nearest point to
        // the centre settles it.
        let nearest = CGPoint(x: min(max(c.x, box.minX), box.maxX), y: min(max(c.y, box.minY), box.maxY))
        return hypot(nearest.x - c.x, nearest.y - c.y) >= radii[ring] + padding
    }

    /// The unit vector from the centre at `angle`.
    static func direction(_ angle: CGFloat) -> CGPoint { CGPoint(x: -sin(angle), y: -cos(angle)) }

    private static func cross(_ a: CGPoint, _ b: CGPoint) -> CGFloat { a.x * b.y - a.y * b.x }

    private static func sector(from inner: CGFloat, to outer: CGFloat, house: Int, in rect: CGRect) -> Path {
        let mid = angle(house: house)
        return closed(arc(radius: outer, from: mid - span / 2, to: mid + span / 2, in: rect)
                      + arc(radius: inner, from: mid + span / 2, to: mid - span / 2, in: rect))
    }

    /// One closed outline through `points`.
    private static func closed(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    /// Points along an arc, one every quarter degree: a curve at any size.
    static func arc(radius r: CGFloat, from start: CGFloat, to end: CGFloat, in rect: CGRect) -> [CGPoint] {
        let steps = max(2, Int((abs(end - start) / (.pi / 720)).rounded(.up)))
        return (0...steps).map { point(angle: start + (end - start) * CGFloat($0) / CGFloat(steps), radius: r, in: rect) }
    }
}

// MARK: - Labels

/// Where every sign number and planet name sits on the wheel.
///
/// Each segment holds its sign number (small, muted, as in the diamond) and
/// its planets. The whole wheel writes full names only where every segment
/// has room for them, and otherwise the diamond's two-letter forms in every
/// segment. As in the diamond, a crowded segment writes smaller than a
/// sparse one: each takes the largest size, up to the wheel's cap, at which
/// all its planets fit inside its lines. Every planet is always written.
struct SudarshanLabels {
    struct Label: Equatable {
        let text: String
        let isNumeral: Bool
        /// The text's box, in the wheel's rect.
        let frame: CGRect
    }

    struct Segment {
        let ring: Int
        let house: Int
        let isLagna: Bool
        let planetSize: CGFloat
        let numeralSize: CGFloat
        let labels: [Label]
    }

    /// Room kept clear between a label's box and a line.
    static let padding: CGFloat = 2.5
    /// Between two labels' boxes.
    static let gap: CGFloat = 2
    /// How far a planet may land from its place in the arrangement.
    static let drift: CGFloat = 4
    /// The smallest a planet is ever written.
    static let smallest: CGFloat = 6

    let full: Bool
    /// False only if a segment overflows even at the smallest size; its
    /// labels then sit as near their place as they can.
    let fits: Bool
    let segments: [Segment]

    /// `planetSize` and `numeralSize` are the largest the type may be, already
    /// capped by the wheel's size as the diamond caps its own.
    init(rings: SudarshanRings, script: NameScript, in rect: CGRect,
         planetSize: CGFloat, numeralSize: CGFloat, allowsFullNames: Bool) {
        let all = (0..<3).flatMap { ring in rings.houses(ring: ring).map { (ring, $0) } }
        if allowsFullNames {
            let laid = all.map { ring, house in
                Self.place(house, ring: ring, script: script, full: true, in: rect, planetSize: planetSize,
                           numeralSize: numeralSize, fallback: false)
            }
            if laid.allSatisfy({ $0 != nil }) {
                full = true
                fits = true
                segments = laid.compactMap { $0 }
                return
            }
        }
        full = false
        var fits = true
        segments = all.map { ring, house in
            var size = planetSize
            while size >= Self.smallest {
                if let segment = Self.place(house, ring: ring, script: script, full: false, in: rect, planetSize: size,
                                            numeralSize: min(numeralSize, size), fallback: false) {
                    return segment
                }
                size -= 0.5
            }
            fits = false
            return Self.place(house, ring: ring, script: script, full: false, in: rect, planetSize: Self.smallest,
                              numeralSize: min(numeralSize, Self.smallest), fallback: true)
                ?? Segment(ring: ring, house: house.number, isLagna: house.isLagna,
                           planetSize: Self.smallest, numeralSize: Self.smallest, labels: [])
        }
        self.fits = fits
    }

    /// The weights the diamond writes with.
    static let planetWeight = Font.Weight.semibold
    static let numeralWeight = Font.Weight.medium

    /// A text's drawn size in the system face, which `BrutFont` resolves to.
    static func measure(_ text: String, size: CGFloat, weight: Font.Weight) -> CGSize {
        let font = UIFont.systemFont(ofSize: size, weight: weight == .semibold ? .semibold : .medium)
        let box = (text as NSString).size(withAttributes: [.font: font])
        return CGSize(width: ceil(box.width), height: ceil(font.lineHeight))
    }

    /// A segment at one size: the planets one to a line under the numeral if
    /// that fits, else two to a line, and so on; then the same with the
    /// numeral leading the first line.
    private static func place(_ house: KundliHouse, ring: Int, script: NameScript, full: Bool, in rect: CGRect,
                              planetSize: CGFloat, numeralSize: CGFloat, fallback: Bool) -> Segment? {
        let names = house.planets.map { full ? $0.name(in: script) : $0.chartLabel(in: script) }
        let arrangements = [false, true].flatMap { inline in
            (1...max(1, names.count)).map { (perLine: $0, inline: inline) }
        }.filter { !($0.inline && names.isEmpty) }
        for (index, arrangement) in arrangements.enumerated() {
            if let labels = place(numeral: "\(house.rashi.number)", planets: names, ring: ring, house: house.number,
                                  in: rect, planetSize: planetSize, numeralSize: numeralSize,
                                  perLine: arrangement.perLine, inline: arrangement.inline,
                                  fallback: fallback && index == arrangements.count - 1) {
                return Segment(ring: ring, house: house.number, isLagna: house.isLagna,
                               planetSize: planetSize, numeralSize: numeralSize, labels: labels)
            }
        }
        return nil
    }

    /// One segment's labels in one arrangement, or nil if they do not fit.
    ///
    /// The labels go in lines: the numeral on a line of its own (or leading
    /// the first line, when `inline`), then the planets in the chart's order,
    /// `perLine` to a line. The first line sits against the ring's outer edge,
    /// so the sign numbers run round each ring like a dial, and each line
    /// after it sits just inward of the one before, so the planets stack along
    /// the radius. A line runs along the ring, square to the radius: across
    /// the page at twelve and six o'clock, down it at three and nine, and on
    /// a slant between, always left to right.
    ///
    /// Each label takes the free spot nearest its place, from a one-point grid
    /// over the segment, keeping its box `padding` clear of every line and
    /// `gap` clear of the other labels. A label that would land more than
    /// `drift` from its place means the arrangement does not fit. With
    /// `fallback`, nothing is refused: a label that cannot fit is drawn at the
    /// segment's centre rather than left out.
    static func place(numeral: String, planets: [String], ring: Int, house: Int, in rect: CGRect,
                      planetSize: CGFloat, numeralSize: CGFloat, perLine: Int = 1, inline: Bool = false,
                      fallback: Bool = false) -> [Label]? {
        let a = SudarshanGeometry.angle(house: house)
        let radii = SudarshanGeometry.radii(in: rect)
        let inner = radii[ring], outer = radii[ring + 1]
        let ray = SudarshanGeometry.direction(a)
        let side = CGPoint(x: -ray.y, y: ray.x)
        let half = outer * sin(SudarshanGeometry.span / 2)
        var spots: [CGPoint] = []
        for r in stride(from: inner, through: outer, by: 1) {
            let p = SudarshanGeometry.point(angle: a, radius: r, in: rect)
            for t in stride(from: -half, through: half, by: 1) {
                spots.append(CGPoint(x: p.x + side.x * t, y: p.y + side.y * t))
            }
        }
        var placed: [Label] = []
        func put(_ text: String, numeral isNumeral: Bool, size: CGSize, towards target: CGPoint) -> Bool {
            let within = fallback ? CGFloat.infinity : drift
            let nearest = spots
                .filter { hypot($0.x - target.x, $0.y - target.y) <= within }
                .sorted { hypot($0.x - target.x, $0.y - target.y) < hypot($1.x - target.x, $1.y - target.y) }
            for spot in nearest {
                let frame = CGRect(x: spot.x - size.width / 2, y: spot.y - size.height / 2, width: size.width, height: size.height)
                guard SudarshanGeometry.holds(frame, ring: ring, house: house, padding: padding, in: rect),
                      !placed.contains(where: { $0.frame.insetBy(dx: -gap, dy: -gap).intersects(frame) })
                else { continue }
                placed.append(Label(text: text, isNumeral: isNumeral, frame: frame))
                return true
            }
            if !fallback { return false }
            // Over a line rather than missing: only when even the smallest type cannot fit.
            let middle = SudarshanGeometry.labelPoint(ring: ring, house: house, in: rect)
            placed.append(Label(text: text, isNumeral: isNumeral, frame: CGRect(
                x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)))
            return true
        }

        // The lines, each a list of (text, is it the numeral, box).
        typealias Item = (text: String, isNumeral: Bool, box: CGSize)
        var lines: [[Item]] = [[(numeral, true, measure(numeral, size: numeralSize, weight: numeralWeight))]]
        let step = max(1, perLine)
        for start in stride(from: 0, to: planets.count, by: step) {
            lines.append(planets[start..<min(start + step, planets.count)].map {
                ($0, false, measure($0, size: planetSize, weight: planetWeight))
            })
        }
        if inline, lines.count > 1 {
            let head = lines.removeFirst()
            lines[0].insert(contentsOf: head, at: 0)
        }

        // How far a box reaches along the radius, and along its line.
        func reach(_ size: CGSize) -> CGFloat { size.width * abs(ray.x) + size.height * abs(ray.y) }
        // Lines run along the ring, square to the radius.
        let axis = CGPoint(x: abs(side.x), y: side.x == 0 ? abs(side.y) : side.y * (side.x < 0 ? -1 : 1))
        func length(_ size: CGSize) -> CGFloat { size.width * abs(axis.x) + size.height * abs(axis.y) }
        let spacing = gap + 0.5

        var previous: [CGRect] = []
        for line in lines {
            let lineReach = line.map { reach($0.box) }.max() ?? 0
            let centre: CGPoint
            if previous.isEmpty {
                // Against the outer edge.
                centre = SudarshanGeometry.point(angle: a, radius: outer - padding - lineReach / 2 - 0.5, in: rect)
            } else {
                let before = CGPoint(x: previous.map(\.midX).reduce(0, +) / CGFloat(previous.count),
                                     y: previous.map(\.midY).reduce(0, +) / CGFloat(previous.count))
                let distance = ((previous.map { reach($0.size) }.max() ?? 0) + lineReach) / 2 + spacing
                centre = CGPoint(x: before.x - ray.x * distance, y: before.y - ray.y * distance)
            }
            var run = -(line.map { length($0.box) }.reduce(0, +) + spacing * CGFloat(line.count - 1)) / 2
            var drawn: [CGRect] = []
            for item in line {
                let t = run + length(item.box) / 2
                run += length(item.box) + spacing
                guard put(item.text, numeral: item.isNumeral, size: item.box,
                          towards: CGPoint(x: centre.x + axis.x * t, y: centre.y + axis.y * t))
                else { return nil }
                drawn.append(placed[placed.count - 1].frame)
            }
            previous = drawn
        }
        return placed
    }
}

// MARK: - Words

/// One house read three ways, for the sheet and for VoiceOver.
enum SudarshanWords {
    struct Line: Equatable {
        /// "From the Lagna", "From the Moon", "From the Sun".
        let from: String
        /// The sign's name in the chosen script.
        let sign: String
        /// The planets' full names in the chosen script; empty for none.
        let planets: [String]
    }

    static func from(ring: Int) -> String {
        switch ring {
        case 0: L10n.string("From the Lagna")
        case 1: L10n.string("From the Moon")
        default: L10n.string("From the Sun")
        }
    }

    static var none: String { L10n.string("No planets") }

    /// The line over the wheel that tells the rings apart.
    static var legend: String { L10n.string("Inner ring from the Lagna, middle from the Moon, outer from the Sun.") }

    static func lines(_ rings: SudarshanRings, house: Int, script: NameScript) -> [Line] {
        (0..<3).compactMap { ring in
            let houses = rings.houses(ring: ring)
            guard houses.indices.contains(house - 1) else { return nil }
            let h = houses[house - 1]
            return Line(from: from(ring: ring), sign: h.rashi.name(in: script), planets: h.planets.map { $0.name(in: script) })
        }
    }

    /// "House 4. From the Lagna: Taurus, Mars. From the Moon: Leo, No planets. ..."
    static func spoken(_ rings: SudarshanRings, house: Int, script: NameScript) -> String {
        let parts = lines(rings, house: house, script: script).map { line in
            "\(line.from): \(line.sign), \(line.planets.isEmpty ? none : line.planets.joined(separator: ", "))"
        }
        return ([L10n.string("House \(house)")] + parts).joined(separator: ". ") + "."
    }
}

// MARK: - The wheel

/// The Sudarshan Chakra: the same sky counted from the Lagna (inner ring),
/// the Moon (middle) and the Sun (outer). A spoke is one house number read
/// in all three; tapping it outlines its three segments and opens a sheet
/// with the three readings.
struct SudarshanView: View {
    let rings: SudarshanRings
    @Binding var selectedHouse: Int?
    let script: NameScript
    /// How much of the wheel is inked, 0 to 1: the inner ring over the first
    /// third, the middle over the second, the outer over the last.
    var drawn: Double = 1

    /// How much of `ring` is inked when the wheel as a whole is `drawn`.
    static func ink(ring: Int, drawn: Double) -> Double {
        min(max(drawn * 3 - Double(ring), 0), 1)
    }

    /// The selection outline's width and how far in from the lines it sits.
    static let outlineWidth: CGFloat = 1.5
    static let outlineInset: CGFloat = Theme.lineWidth / 2 + outlineWidth / 2 + 0.5

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(SudarshanWords.legend)
                .font(.brutBody(13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            wheel
                .frame(maxWidth: 380)
                .frame(maxWidth: .infinity)
                .padding(14)
                .brutCard()
        }
        .sheet(item: Binding(
            get: { selectedHouse.map(SudarshanPick.init) },
            set: { selectedHouse = $0?.house }
        )) { pick in
            SudarshanHouseSheet(rings: rings, house: pick.house, script: script)
        }
    }

    /// The wheel alone. Not private, so a picture can draw it by itself.
    var wheel: some View {
        SudarshanWheel(rings: rings, selectedHouse: $selectedHouse, script: script, drawn: drawn)
    }
}

/// The three rings, their labels, and a VoiceOver element per spoke.
private struct SudarshanWheel: View {
    let rings: SudarshanRings
    @Binding var selectedHouse: Int?
    let script: NameScript
    let drawn: Double

    /// Capped by the wheel's size, as the diamond caps its labels: the
    /// segments do not grow with Dynamic Type.
    @ScaledMetric(relativeTo: .footnote) private var glyphSize: CGFloat = 15
    @ScaledMetric(relativeTo: .caption2) private var numeralSize: CGFloat = 11
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            let labels = Self.labels(
                rings: rings, script: script, in: rect,
                planetSize: min(glyphSize, side * 0.036), numeralSize: min(numeralSize, side * 0.034),
                allowsFullNames: !typeSize.isAccessibilitySize
            )
            ZStack {
                Canvas { context, _ in draw(in: &context, rect: rect, labels: labels) }
                    .accessibilityHidden(true)
                ForEach(1...12, id: \.self) { house in
                    SpokeRegion(house: house)
                        .fill(Color.clear)
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel(SudarshanWords.spoken(rings, house: house, script: script))
                        .accessibilityHint(L10n.string("Opens this house's details"))
                        .accessibilityAddTraits(selectedHouse == house ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { select(house) }
                        .accessibilitySortPriority(Double(12 - house))
                }
            }
            .frame(width: side, height: side)
            .contentShape(Circle())
            .gesture(SpatialTapGesture().onEnded { tap in
                if let house = SudarshanGeometry.house(at: tap.location, in: rect) { select(house) }
            })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(ChartCatalogue.entry(.sudarshan).title)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// The last few layouts. Laying out the labels tries many spots, and the
    /// wheel redraws on every tap; the answer only changes with the chart,
    /// the names, the size and the text size.
    private static var recent: [(key: String, labels: SudarshanLabels)] = []

    private static func labels(rings: SudarshanRings, script: NameScript, in rect: CGRect,
                               planetSize: CGFloat, numeralSize: CGFloat, allowsFullNames: Bool) -> SudarshanLabels {
        let planets = (0..<3).map { ring in
            rings.houses(ring: ring).map { "\($0.rashi.rawValue):" + $0.planets.map(\.name).joined(separator: ",") }.joined(separator: ";")
        }
        let key = ([script.rawValue, "\(rect.width)", "\(planetSize)", "\(numeralSize)", "\(allowsFullNames)"] + planets)
            .joined(separator: "|")
        if let hit = recent.first(where: { $0.key == key }) { return hit.labels }
        let labels = SudarshanLabels(rings: rings, script: script, in: rect, planetSize: planetSize,
                                     numeralSize: numeralSize, allowsFullNames: allowsFullNames)
        recent = Array(([(key, labels)] + recent).prefix(4))
        return labels
    }

    private func select(_ house: Int) {
        selectedHouse = selectedHouse == house ? nil : house
    }

    /// Washes, then lines, then the selection, then the labels, each ring at
    /// its own ink. The lines of rings at the same ink are stroked as one
    /// path, so where a spoke meets a circle the translucent line colour is
    /// never laid twice.
    private func draw(in context: inout GraphicsContext, rect: CGRect, labels: SudarshanLabels) {
        let radii = SudarshanGeometry.radii(in: rect)
        let inks = (0..<3).map { SudarshanView.ink(ring: $0, drawn: drawn) }
        // Each ring's own outer circle and spokes (and the inner ring the hub).
        func lines(_ ring: Int) -> Path {
            var path = Path()
            if ring == 0 { path.addLines(SudarshanGeometry.arc(radius: radii[0], from: 0, to: 2 * .pi, in: rect)) }
            path.addLines(SudarshanGeometry.arc(radius: radii[ring + 1], from: 0, to: 2 * .pi, in: rect))
            for spoke in 0..<12 {
                let a = SudarshanGeometry.angle(house: spoke + 1) + SudarshanGeometry.span / 2
                path.move(to: SudarshanGeometry.point(angle: a, radius: radii[ring], in: rect))
                path.addLine(to: SudarshanGeometry.point(angle: a, radius: radii[ring + 1], in: rect))
            }
            return path
        }
        for ring in 0..<3 where inks[ring] > 0 {
            var layer = context
            layer.opacity = inks[ring]
            for house in 1...12 {
                if let fill = fill(house: house) {
                    layer.fill(SudarshanGeometry.segment(ring: ring, house: house, in: rect), with: .color(fill))
                }
            }
        }
        for ink in Set(inks) where ink > 0 {
            var layer = context
            layer.opacity = ink
            var path = Path()
            for ring in 0..<3 where inks[ring] == ink { path.addPath(lines(ring)) }
            layer.stroke(path, with: .color(Theme.chartLine), lineWidth: Theme.lineWidth)
        }
        for ring in 0..<3 where inks[ring] > 0 {
            var layer = context
            layer.opacity = inks[ring]
            if let selectedHouse {
                layer.stroke(
                    SudarshanGeometry.outline(ring: ring, house: selectedHouse, inset: SudarshanView.outlineInset, in: rect),
                    with: .color(Theme.accent), style: StrokeStyle(lineWidth: SudarshanView.outlineWidth, lineJoin: .round)
                )
            }
            for segment in labels.segments where segment.ring == ring {
                for label in segment.labels {
                    let size = label.isNumeral ? segment.numeralSize : segment.planetSize
                    let weight = label.isNumeral ? SudarshanLabels.numeralWeight : SudarshanLabels.planetWeight
                    let color = label.isNumeral ? (segment.isLagna ? Theme.accent : Theme.muted) : Theme.fg
                    let text = Text(verbatim: label.text)
                        .font(BrutFont.scaled(size: size, weight: weight).font(at: .large))
                        .foregroundStyle(color)
                    layer.draw(text, at: CGPoint(x: label.frame.midX, y: label.frame.midY))
                }
            }
        }
    }

    /// House 1 of each ring carries the diamond's Lagna wash; the selected
    /// spoke the diamond's selected wash; alternate houses the faintest one.
    private func fill(house: Int) -> Color? {
        if selectedHouse == house { return Theme.accent.opacity(0.28) }
        if house == 1 { return Theme.accent.opacity(0.10) }
        return house.isMultiple(of: 2) ? Theme.fg.opacity(0.03) : nil
    }
}

/// A house's whole spoke, hub to rim: one VoiceOver element.
private struct SpokeRegion: Shape {
    let house: Int
    func path(in rect: CGRect) -> Path { SudarshanGeometry.spoke(house: house, in: rect) }
}

/// The house a sheet is open for.
struct SudarshanPick: Identifiable {
    let house: Int
    var id: Int { house }
}

// MARK: - The sheet

/// One house number read from the Lagna, the Moon and the Sun. Laid out as
/// the house sheet is: the same header, type, dividers and detents.
struct SudarshanHouseSheet: View {
    let rings: SudarshanRings
    let house: Int
    let script: NameScript

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Atmosphere(mood: .dusk)
                ScrollView { details }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.scaled(size: 14, weight: .bold))
                        .foregroundStyle(Theme.fg)
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.bg)
    }

    /// Everything under the sheet's toolbar.
    var details: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text(ChartCatalogue.entry(.sudarshan).title)
                    .eyebrow()
                Text(L10n.string("House \(house)"))
                    .font(.brutDisplay(44))
                    .tracking(-44 * 0.035)
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(SudarshanWords.lines(rings, house: house, script: script).enumerated()), id: \.offset) { index, line in
                    if index > 0 { BrutDivider() }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(line.from)
                            .eyebrow()
                        Text(line.sign)
                            .font(.scaled(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                        Text(line.planets.isEmpty ? SudarshanWords.none : line.planets.joined(separator: ", "))
                            .font(.brutBody(15))
                            .foregroundStyle(line.planets.isEmpty ? Theme.muted : Theme.fg)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .overlay(alignment: .top) { BrutDivider() }
            .overlay(alignment: .bottom) { BrutDivider() }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
