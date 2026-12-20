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
    /// near the centre a segment is too narrow to hold anything. No band is
    /// shallower than 0.22 of the radius.
    static let edges: [CGFloat] = [0.1, 0.52, 0.76, 1]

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

/// Where every sign number and planet sits on the wheel: a pure function of
/// the rings, the wheel's rect and the name script.
///
/// Labels follow the ring, as the chakra is drawn by hand. One segment is laid
/// out as it sits at twelve o'clock: the sign number centred on the top row,
/// on the rim side, and under it rows of planets, centred, in the diamond's
/// order reading left to right, each row holding as many as the segment's
/// width there allows, rows filling from the rim toward the centre. Every
/// other segment is that layout turned about the wheel's centre by its
/// mid-angle. Where the turn would leave text more than a quarter turn from
/// upright (houses 5 to 9), each label is turned half a turn in place and the
/// order along each row is reversed, so the planets still read in order.
///
/// One planet size and one sign-number size serve the whole wheel. The
/// planet size is the largest, up to the diamond's cap, at which the fullest
/// segment of every ring fits; it never goes under the floor. A segment that
/// does not fit at the floor shows the planets that fit and a muted "+N" in
/// its last place. A wheel too small to show a planet beside a count draws
/// the sign numbers only. The sheet and VoiceOver always name every planet.
struct SudarshanLayout {
    enum Kind: Equatable { case numeral, planet, more }

    struct Label: Equatable {
        let text: String
        let kind: Kind
        let ring: Int
        let house: Int
        /// The centre of the text, in the wheel's rect.
        let center: CGPoint
        /// How far the text is turned on screen, in radians, clockwise
        /// positive as `CGAffineTransform` turns.
        let angle: CGFloat
        /// The text's box before it is turned.
        let box: CGSize
        let size: CGFloat

        /// The four corners of the turned box, in order around it.
        var corners: [CGPoint] {
            let c = cos(angle), s = sin(angle)
            return [(-1, -1), (1, -1), (1, 1), (-1, 1)].map { (x: CGFloat, y: CGFloat) in
                let dx = x * box.width / 2, dy = y * box.height / 2
                return CGPoint(x: center.x + dx * c - dy * s, y: center.y + dx * s + dy * c)
            }
        }
    }

    /// One row of the twelve o'clock segment: how far out it sits, how many
    /// places it has (a place's width plus the gap apart), and how wide a
    /// run of boxes, centred, it can hold.
    struct Row: Equatable {
        let radius: CGFloat
        let places: Int
        /// A full row's step: a place's width plus the gap.
        let tight: CGFloat
        let width: CGFloat
        let place: CGFloat

        /// The step between `count` labels: a row with room spreads them,
        /// up to half a box apart, never closer than a full row. It depends
        /// only on the row and the count, so every segment of a ring with
        /// the same count matches.
        func step(for count: Int) -> CGFloat {
            max(tight, min(width / CGFloat(max(count, 1)), place * 1.5))
        }
    }

    /// Room kept clear between a label's box and a line.
    static let padding: CGFloat = 2
    /// Between two labels' boxes.
    static let gap: CGFloat = 1.5

    /// The diamond's cap for its two-letter forms.
    static func cap(side: CGFloat) -> CGFloat { side * 0.036 }
    /// 7.5 points on a 320-point wheel.
    static func floor(side: CGFloat) -> CGFloat { side * 7.5 / 320 }
    /// The sign numbers: 8 points on a 320-point wheel.
    static func numeral(side: CGFloat) -> CGFloat { side * 8 / 320 }

    static let planetWeight = Font.Weight.semibold
    static let numeralWeight = Font.Weight.medium

    let planetSize: CGFloat
    let numeralSize: CGFloat
    let labels: [Label]

    init(rings: SudarshanRings, script: NameScript, in rect: CGRect) {
        let side = min(rect.width, rect.height)
        let numeralSize = Self.numeral(side: side)
        let floor = Self.floor(side: side)
        let fullest = (0..<3).map { ring in rings.houses(ring: ring).map(\.planets.count).max() ?? 0 }
        func holdsAll(_ size: CGFloat) -> Bool {
            zip(Self.capacity(planetSize: size, numeralSize: numeralSize, in: rect), fullest).allSatisfy { $0 >= $1 }
        }
        // The largest size, in quarter points from the floor up to the cap,
        // at which every ring's fullest segment fits.
        let steps = max(0, Int(((Self.cap(side: side) - floor) / 0.25).rounded(.down)))
        var low = 0, high = steps
        if holdsAll(floor + CGFloat(high) * 0.25) {
            low = high
        } else {
            while high - low > 1 {
                let middle = (low + high) / 2
                if holdsAll(floor + CGFloat(middle) * 0.25) { low = middle } else { high = middle }
            }
        }
        let size = floor + CGFloat(low) * 0.25
        self.planetSize = size
        self.numeralSize = numeralSize

        let grids = (0..<3).map { Self.grid(ring: $0, planetSize: size, numeralSize: numeralSize, in: rect) }
        // A ring that holds a planet only where a count is needed could not
        // show a planet beside its count: then the wheel shows numbers only.
        let honest = zip(grids, fullest).allSatisfy { grid, fullest in
            grid.numeral != nil && grid.capacity >= min(fullest, 2)
        }

        let centre = SudarshanGeometry.centre(rect)
        var labels: [Label] = []
        for ring in 0..<3 {
            let grid = grids[ring]
            guard let numeralRadius = grid.numeral else { continue }
            for house in rings.houses(ring: ring) {
                let mid = SudarshanGeometry.angle(house: house.number)
                // Houses 5 to 9 sit below the wheel's middle.
                let flipped = abs(atan2(sin(mid), cos(mid))) > .pi / 2 + 1e-9
                let turn = -mid + (flipped ? .pi : 0)
                func label(_ text: String, _ kind: Kind, size: CGFloat, across u: CGFloat, out r: CGFloat) -> Label {
                    // The twelve o'clock place, turned anticlockwise by `mid`.
                    let dx = u, dy = -r
                    let point = CGPoint(x: centre.x + dx * cos(-mid) - dy * sin(-mid),
                                        y: centre.y + dx * sin(-mid) + dy * cos(-mid))
                    let box = Self.measure(text, size: size, weight: kind == .planet ? Self.planetWeight : Self.numeralWeight)
                    return Label(text: text, kind: kind, ring: ring, house: house.number,
                                 center: point, angle: turn, box: box, size: size)
                }
                labels.append(label("\(house.rashi.number)", .numeral, size: numeralSize, across: 0, out: numeralRadius))
                guard honest else { continue }
                let planets = Self.ordered(house.planets)
                let overflow = planets.count > grid.capacity
                let shown = overflow ? Array(planets.prefix(grid.capacity - 1)) : planets
                var texts: [(String, Kind)] = shown.map { ($0.chartLabel(in: script), .planet) }
                if overflow { texts.append(("+\(planets.count - shown.count)", .more)) }
                // The occupied places, filled from the rim inward, the same in
                // every segment; each row's places left to right at twelve o'clock.
                var slots: [[(u: CGFloat, r: CGFloat)]] = []
                var left = texts.count
                for row in grid.rows where left > 0 {
                    let count = min(row.places, left)
                    let step = row.step(for: count)
                    slots.append((0..<count).map { ((CGFloat($0) - CGFloat(count - 1) / 2) * step, row.radius) })
                    left -= count
                }
                // A turned segment's reader starts at the centre-side row and
                // reads each row from what was its right.
                if flipped { slots = slots.reversed().map { $0.reversed() } }
                for (item, slot) in zip(texts, slots.joined()) {
                    labels.append(label(item.0, item.1, size: size, across: slot.u, out: slot.r))
                }
            }
        }
        self.labels = labels
    }

    /// The diamond's order: Sun, Moon, Mars, Mercury, Jupiter, Venus, Saturn, Rahu, Ketu.
    static func ordered(_ planets: [ChartPlanet]) -> [ChartPlanet] {
        planets.sorted { (ChartPlanet.order.firstIndex(of: $0.name) ?? 99) < (ChartPlanet.order.firstIndex(of: $1.name) ?? 99) }
    }

    /// How many planets one sign can hold in each ring at `planetSize`.
    static func capacity(planetSize: CGFloat, numeralSize: CGFloat? = nil, in rect: CGRect) -> [Int] {
        let numeral = numeralSize ?? Self.numeral(side: min(rect.width, rect.height))
        return (0..<3).map { grid(ring: $0, planetSize: planetSize, numeralSize: numeral, in: rect).capacity }
    }

    /// One ring's twelve o'clock segment at these sizes: the sign number's
    /// radius (nil if it does not fit) and the planet rows under it. Places
    /// are sized for the widest and tallest two-letter form in any script
    /// (and a count), so they are the same in every language.
    static func grid(ring: Int, planetSize: CGFloat, numeralSize: CGFloat, in rect: CGRect)
        -> (numeral: CGFloat?, rows: [Row], capacity: Int) {
        let radii = SudarshanGeometry.radii(in: rect)
        let inner = radii[ring], outer = radii[ring + 1]
        let place = Self.place(size: planetSize)
        let number = (1...12).map { measure("\($0)", size: numeralSize, weight: numeralWeight) }
            .reduce(CGSize.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
        let half = SudarshanGeometry.span / 2
        // A box centred `u` across and `r` out, at twelve o'clock, clear of
        // both circles and both spokes by the padding.
        func fits(_ box: CGSize, across u: CGFloat, out r: CGFloat) -> Bool {
            let left = u - box.width / 2, right = u + box.width / 2
            let bottom = r - box.height / 2, top = r + box.height / 2
            for (x, y) in [(left, bottom), (left, top), (right, bottom), (right, top)] {
                if (x * x + y * y).squareRoot() > outer - padding { return false }
                if x * cos(half) - y * sin(half) > -padding { return false }
                if -x * cos(half) - y * sin(half) > -padding { return false }
            }
            let nx = min(max(0, left), right), ny = min(max(0, bottom), top)
            return (nx * nx + ny * ny).squareRoot() >= inner + padding
        }
        // The highest radius at or under `start` where one box fits, centred.
        func settle(_ box: CGSize, from start: CGFloat) -> CGFloat? {
            var r = start
            while r - box.height / 2 >= inner + padding {
                if fits(box, across: 0, out: r) { return r }
                r -= 0.25
            }
            return nil
        }
        guard let numeral = settle(number, from: outer - padding - number.height / 2) else { return (nil, [], 0) }
        var rows: [Row] = []
        var start = numeral - number.height / 2 - gap - place.height / 2
        let step = place.width + gap
        while let r = settle(place, from: start) {
            var places = 1
            while fits(place, across: CGFloat(places) * step / 2, out: r) { places += 1 }
            // The widest centred run: the farthest a box's centre can sit
            // from the middle, plus a box.
            var reach: CGFloat = 0
            while fits(place, across: reach + 0.25, out: r) { reach += 0.25 }
            rows.append(Row(radius: r, places: places, tight: step, width: 2 * reach + place.width, place: place.width))
            start = r - place.height - gap
        }
        return (numeral, rows, rows.map(\.places).reduce(0, +))
    }

    /// One place on a row: the widest and tallest two-letter form in any
    /// script at `size`, or a count.
    static func place(size: CGFloat) -> CGSize {
        let names = NameScript.allCases.flatMap { script in
            ChartPlanet.order.map { ChartPlanet(name: $0, sign: "", degree: 0, house: 0, retrograde: false, nakshatra: nil).chartLabel(in: script) }
        } + ["+8"]
        return names.map { measure($0, size: size, weight: planetWeight) }
            .reduce(CGSize.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
    }

    /// A text's drawn box in the system face, which `BrutFont` resolves to.
    /// Taller than the face's line where a script's marks need it.
    static func measure(_ text: String, size: CGFloat, weight: Font.Weight) -> CGSize {
        let font = UIFont.systemFont(ofSize: size, weight: weight == .semibold ? .semibold : .medium)
        let box = (text as NSString).size(withAttributes: [.font: font])
        return CGSize(width: ceil(box.width), height: ceil(max(box.height, font.lineHeight)))
    }

    /// What a layout depends on, so a view can keep one until it changes.
    struct Key: Equatable {
        let rings: [[String]]
        let rect: CGRect
        let script: NameScript

        init(rings: SudarshanRings, rect: CGRect, script: NameScript) {
            self.rings = (0..<3).map { ring in
                rings.houses(ring: ring).map { house in
                    "\(house.rashi.number):" + house.planets.map(\.name).joined(separator: ",")
                }
            }
            self.rect = rect
            self.script = script
        }
    }
}

/// One wheel's last layout, held in that view's state, so `body` (which a
/// drawing animation re-evaluates every frame) does not lay it out again.
final class SudarshanLayoutStore {
    private var key: SudarshanLayout.Key?
    private var layout: SudarshanLayout?

    func layout(rings: SudarshanRings, script: NameScript, in rect: CGRect) -> SudarshanLayout {
        let key = SudarshanLayout.Key(rings: rings, rect: rect, script: script)
        if key == self.key, let layout { return layout }
        let layout = SudarshanLayout(rings: rings, script: script, in: rect)
        self.key = key
        self.layout = layout
        return layout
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

    static var none: String { L10n.string("No planets") }

    /// The line over the wheel that tells the rings apart.
    static var legend: String { L10n.string("Inner ring from the Lagna, middle from the Moon, outer from the Sun.") }

    /// `SudarshanRings.reading(house:)`, in names.
    static func lines(_ rings: SudarshanRings, house: Int, script: NameScript) -> [Line] {
        rings.reading(house: house).map { from, house in
            Line(from: from, sign: house.rashi.name(in: script),
                 planets: SudarshanLayout.ordered(house.planets).map { $0.name(in: script) })
        }
    }

    /// "House 4. From the Lagna: Taurus, Mars. ...", each sentence from the
    /// catalogue so each language ends its sentences its own way.
    static func spoken(_ rings: SudarshanRings, house: Int, script: NameScript) -> String {
        let sentences = lines(rings, house: house, script: script).enumerated().map { ring, line -> String in
            let planets = line.planets.isEmpty ? none : line.planets.joined(separator: ", ")
            switch ring {
            case 0: return L10n.string("From the Lagna: \(line.sign), \(planets).")
            case 1: return L10n.string("From the Moon: \(line.sign), \(planets).")
            default: return L10n.string("From the Sun: \(line.sign), \(planets).")
            }
        }
        return ([L10n.string("House \(house).")] + sentences).joined(separator: " ")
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
    /// The `MotionGate` key under which the wheel draws itself, once, the
    /// first time it is seen. Nil: it is simply there.
    var drawsItselfAs: String? = nil

    /// Not yet seen, and due to draw itself: the wheel waits undrawn.
    @State private var waiting: Bool
    @State private var drawing: Date?
    @State private var run: Task<Void, Never>?
    @Environment(\.pageIsShowing) private var pageIsShowing

    /// How long the wheel takes to draw itself, a ring a third of it.
    static let drawFor = 1.2

    init(rings: SudarshanRings, selectedHouse: Binding<Int?>, script: NameScript, drawn: Double = 1, drawsItselfAs: String? = nil) {
        self.rings = rings
        _selectedHouse = selectedHouse
        self.script = script
        self.drawn = drawn
        self.drawsItselfAs = drawsItselfAs
        _waiting = State(initialValue: drawsItselfAs.map { MotionGate.shouldPlay($0, .onceEver) } ?? false)
    }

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
            SudarshanWheel(rings: rings, selectedHouse: $selectedHouse, script: script,
                           drawn: waiting ? 0 : drawn, drawing: drawing)
                .frame(maxWidth: 380)
                .frame(maxWidth: .infinity)
                .padding(14)
                .brutCard()
                .onFirstVisible(0.8) { if waiting { play() } }
                .onChange(of: pageIsShowing) { _, showing in
                    if !showing { finish() }
                }
                .onDisappear(perform: finish)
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
        SudarshanWheel(rings: rings, selectedHouse: $selectedHouse, script: script, drawn: drawn, drawing: nil)
    }

    private func play() {
        guard let key = drawsItselfAs, !Theme.reducesMotion else { return finish() }
        MotionGate.recordPlayed(key, .onceEver)
        waiting = false
        drawing = .now
        run = Task {
            try? await Task.sleep(for: .seconds(Self.drawFor))
            guard !Task.isCancelled else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            finish()
        }
    }

    /// Drawn, at once: when it ends, and when the screen goes mid-draw.
    private func finish() {
        run?.cancel()
        run = nil
        waiting = false
        drawing = nil
    }
}

/// The three rings, their labels, and a VoiceOver element per spoke. The
/// wheel's own text is sized by the wheel, not by Dynamic Type; the legend,
/// the key and the sheet grow with it.
private struct SudarshanWheel: View {
    let rings: SudarshanRings
    @Binding var selectedHouse: Int?
    let script: NameScript
    let drawn: Double
    /// When the wheel began drawing itself; nil at rest.
    let drawing: Date?
    @State private var store = SudarshanLayoutStore()

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            // Laid out here, once per chart and size: a frame of the drawing
            // only draws it.
            let layout = store.layout(rings: rings, script: script, in: rect)
            // Nothing invisible can be tapped or read: the spokes are live once
            // the wheel is drawn.
            let live = drawing == nil && drawn >= 1
            ZStack {
                if let drawing {
                    SwiftUI.TimelineView(.animation) { frame in
                        let drawn = Ink.phase(frame.date.timeIntervalSince(drawing), 0, SudarshanView.drawFor)
                        Canvas { context, _ in draw(in: &context, rect: rect, layout: layout, drawn: drawn) }
                    }
                    .accessibilityHidden(true)
                } else {
                    Canvas { context, _ in draw(in: &context, rect: rect, layout: layout, drawn: drawn) }
                        .accessibilityHidden(true)
                }
                if live { spokes }
            }
            .frame(width: side, height: side)
            .contentShape(Circle())
            .gesture(SpatialTapGesture().onEnded { tap in
                if let house = SudarshanGeometry.house(at: tap.location, in: rect) { select(house) }
            }, including: live ? .all : .none)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(ChartCatalogue.entry(.sudarshan).title)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// A VoiceOver element per spoke.
    private var spokes: some View {
        ForEach(1...12, id: \.self) { house in
                    SpokeRegion(house: house)
                        .fill(Color.clear)
                        .allowsHitTesting(false)
                        .contentShape(.accessibility, SpokeRegion(house: house))
                        .accessibilityElement()
                        .accessibilityLabel(SudarshanWords.spoken(rings, house: house, script: script))
                        .accessibilityHint(L10n.string("Opens this house's details"))
                        .accessibilityAddTraits(selectedHouse == house ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { select(house) }
                        .accessibilitySortPriority(Double(12 - house))
        }
    }

    private func select(_ house: Int) {
        selectedHouse = selectedHouse == house ? nil : house
    }

    /// Washes, then lines, then the selection, then the labels, each ring at
    /// its own ink. The lines of rings at the same ink are stroked as one
    /// path, so where a spoke meets a circle the translucent line colour is
    /// never laid twice.
    private func draw(in context: inout GraphicsContext, rect: CGRect, layout: SudarshanLayout, drawn: Double) {
        let radii = SudarshanGeometry.radii(in: rect)
        let inks = (0..<3).map { SudarshanView.ink(ring: $0, drawn: drawn) }
        // Each ring turns half a house into place as it inks.
        let centre = SudarshanGeometry.centre(rect)
        func inked(_ ink: Double) -> GraphicsContext {
            var layer = context
            layer.opacity = ink
            let turn = (1 - Ink.easeOut(ink)) * Double(SudarshanGeometry.span) * 0.5
            if turn > 0 {
                layer.translateBy(x: centre.x, y: centre.y)
                layer.rotate(by: .radians(-turn))
                layer.translateBy(x: -centre.x, y: -centre.y)
            }
            return layer
        }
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
            let layer = inked(inks[ring])
            for house in 1...12 {
                if let fill = fill(house: house) {
                    layer.fill(SudarshanGeometry.segment(ring: ring, house: house, in: rect), with: .color(fill))
                }
            }
        }
        for ink in Set(inks) where ink > 0 {
            let layer = inked(ink)
            var path = Path()
            for ring in 0..<3 where inks[ring] == ink { path.addPath(lines(ring)) }
            layer.stroke(path, with: .color(Theme.chartLine), lineWidth: Theme.lineWidth)
        }
        for ring in 0..<3 where inks[ring] > 0 {
            let layer = inked(inks[ring])
            if let selectedHouse {
                layer.stroke(
                    SudarshanGeometry.outline(ring: ring, house: selectedHouse, inset: SudarshanView.outlineInset, in: rect),
                    with: .color(Theme.accent), style: StrokeStyle(lineWidth: SudarshanView.outlineWidth, lineJoin: .round)
                )
            }
            for label in layout.labels where label.ring == ring {
                let weight = label.kind == .planet ? SudarshanLayout.planetWeight : SudarshanLayout.numeralWeight
                let color: Color = switch label.kind {
                case .planet: Theme.fg
                case .more: Theme.muted
                case .numeral: label.house == 1 ? Theme.accent : Theme.muted
                }
                let text = Text(verbatim: label.text)
                    .font(BrutFont.scaled(size: label.size, weight: weight).font(at: .large))
                    .foregroundStyle(color)
                var turned = layer
                turned.translateBy(x: label.center.x, y: label.center.y)
                turned.rotate(by: .radians(label.angle))
                turned.draw(text, at: .zero)
            }
        }
    }

    /// House 1 of each ring carries the diamond's Lagna wash, alternate
    /// houses the faintest one. Selection is the outline alone.
    private func fill(house: Int) -> Color? {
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
