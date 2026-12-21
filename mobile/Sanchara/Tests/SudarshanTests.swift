import SwiftUI
import XCTest
@testable import Sanchara

/// The Sudarshan Chakra: three rings of twelve houses, counted from the
/// Lagna (inner), the Moon (middle) and the Sun (outer).
final class SudarshanTests: XCTestCase {

    private let square = CGRect(x: 0, y: 0, width: 300, height: 300)

    /// Runs `body` with the app in `code`, then puts the language back.
    private func inLanguage(_ code: String, _ body: () throws -> Void) rethrows {
        let start = AppLanguage.shared.code
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: "AppleLanguages")
        let shared = UserDefaults(suiteName: ChartCache.appGroup)
        let mirror = shared?.object(forKey: AppLanguage.mirrorKey)
        defer {
            AppLanguage.shared.apply(code: start)
            defaults.set(before, forKey: "AppleLanguages")
            shared?.set(mirror, forKey: AppLanguage.mirrorKey)
        }
        AppLanguage.shared.apply(code: code)
        try body()
    }

    private func planet(_ name: String, _ sign: String, house: Int, degree: Double = 10) -> ChartPlanet {
        ChartPlanet(name: name, sign: sign, degree: degree, house: house, retrograde: false, nakshatra: nil)
    }

    /// Aries rising; Sun in Leo, Moon in Scorpio, Mars in Aries, Saturn in Pisces.
    private func rings() throws -> SudarshanRings {
        try XCTUnwrap(SudarshanRings(chart: NatalChart(
            tradition: "vedic",
            ascendant: .init(sign: "Aries", degree: 3),
            planets: [
                planet("Sun", "Leo", house: 5, degree: 20),
                planet("Moon", "Scorpio", house: 8, degree: 7),
                planet("Mars", "Aries", house: 1),
                planet("Saturn", "Pisces", house: 12),
            ],
            moonSign: "Scorpio",
            sunSign: "Leo",
            ayanamsa: 24.17,
            dasha: nil,
            derived: nil
        )))
    }

    // MARK: - Geometry

    func testTopCentreTwentyPointsInIsHouseOne() {
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 150, y: 20), in: square), 1)
    }

    func testNineOClockIsHouseFour() {
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 20, y: 150), in: square), 4)
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 100, y: 150), in: square), 4)
    }

    func testHousesRunAnticlockwise() {
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 280, y: 150), in: square), 10)
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 150, y: 280), in: square), 7)
        // Just left of twelve o'clock is still house 1; further round is house 2.
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 140, y: 20), in: square), 1)
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 90, y: 30), in: square), 2)
        XCTAssertEqual(SudarshanGeometry.house(at: CGPoint(x: 210, y: 30), in: square), 12)
    }

    func testTheCentreIsNoHouse() {
        XCTAssertNil(SudarshanGeometry.house(at: CGPoint(x: 150, y: 150), in: square))
        XCTAssertNil(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150), in: square))
    }

    func testOutsideTheOuterRingIsNoHouse() {
        XCTAssertNil(SudarshanGeometry.house(at: CGPoint(x: 5, y: 5), in: square))
        XCTAssertNil(SudarshanGeometry.house(at: CGPoint(x: 295, y: 295), in: square))
        XCTAssertNil(SudarshanGeometry.house(at: CGPoint(x: 150, y: -1), in: square))
    }

    func testRingsRunInnerToOuter() {
        let radii = SudarshanGeometry.radii(in: square)
        XCTAssertEqual(radii.count, 4)
        for ring in 0..<3 {
            let r = (radii[ring] + radii[ring + 1]) / 2
            XCTAssertEqual(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150 - r), in: square), ring)
        }
    }

    func testAPointOnARingEdgeBelongsToOneRing() {
        let radii = SudarshanGeometry.radii(in: square)
        // The edge between two rings belongs to the outer one.
        for ring in 1..<3 {
            XCTAssertEqual(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150 - radii[ring]), in: square), ring)
            XCTAssertEqual(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150 - radii[ring] + 0.01), in: square), ring - 1)
        }
        // The hub's edge is the inner ring; the outer edge is still the outer ring.
        XCTAssertEqual(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150 - radii[0] - 1e-9), in: square), 0)
        XCTAssertNil(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150 - radii[0] + 0.01), in: square))
        XCTAssertEqual(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150 - radii[3]), in: square), 2)
        XCTAssertNil(SudarshanGeometry.ring(at: CGPoint(x: 150, y: 150 - radii[3] - 0.01), in: square))
    }

    func testAPointOnASpokeBelongsToOneHouse() {
        // The spoke between houses 1 and 2, fifteen degrees anticlockwise of twelve.
        let a = CGFloat.pi / 12
        let r: CGFloat = 100
        func at(_ angle: CGFloat) -> Int? {
            SudarshanGeometry.house(at: CGPoint(x: 150 - r * sin(angle), y: 150 - r * cos(angle)), in: square)
        }
        XCTAssertEqual(at(a - 0.001), 1)
        XCTAssertEqual(at(a + 0.001), 2)
        XCTAssertTrue([1, 2].contains(at(a)))
        // Across twelve o'clock, house 12 meets house 1.
        XCTAssertEqual(at(-a - 0.001), 12)
        XCTAssertEqual(at(-a + 0.001), 1)
    }

    func testEverySegmentsCentreIsItsOwnHouseAndRing() {
        for ring in 0..<3 {
            for house in 1...12 {
                let point = SudarshanGeometry.labelPoint(ring: ring, house: house, in: square)
                XCTAssertEqual(SudarshanGeometry.house(at: point, in: square), house, "ring \(ring) house \(house)")
                XCTAssertEqual(SudarshanGeometry.ring(at: point, in: square), ring, "ring \(ring) house \(house)")
                XCTAssertTrue(SudarshanGeometry.segment(ring: ring, house: house, in: square).contains(point),
                              "ring \(ring) house \(house)")
            }
        }
    }

    func testTheSelectionOutlineStaysInsideItsSegment() {
        for ring in 0..<3 {
            for house in [1, 4, 7, 10, 11] {
                let path = SudarshanGeometry.outline(ring: ring, house: house, inset: 2, in: square)
                var points: [CGPoint] = []
                path.forEach { element in
                    switch element {
                    case .move(let p), .line(let p): points.append(p)
                    case .quadCurve(let p, _), .curve(let p, _, _): points.append(p)
                    case .closeSubpath: break
                    }
                }
                XCTAssertFalse(points.isEmpty)
                for point in points {
                    let box = CGRect(x: point.x, y: point.y, width: 0, height: 0)
                    XCTAssertTrue(SudarshanGeometry.holds(box, ring: ring, house: house, padding: 1.99, in: square),
                                  "ring \(ring) house \(house) \(point)")
                }
            }
        }
    }

    // MARK: - Ink

    func testEachRingInksInItsOwnThird() {
        XCTAssertEqual(SudarshanView.ink(ring: 0, drawn: 0), 0)
        XCTAssertEqual(SudarshanView.ink(ring: 0, drawn: 1.0 / 6), 0.5, accuracy: 1e-9)
        XCTAssertEqual(SudarshanView.ink(ring: 0, drawn: 1.0 / 3), 1, accuracy: 1e-9)
        XCTAssertEqual(SudarshanView.ink(ring: 1, drawn: 1.0 / 3), 0, accuracy: 1e-9)
        XCTAssertEqual(SudarshanView.ink(ring: 1, drawn: 0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(SudarshanView.ink(ring: 2, drawn: 0.5), 0)
        XCTAssertEqual(SudarshanView.ink(ring: 2, drawn: 0.9), 0.7, accuracy: 1e-9)
        for ring in 0..<3 {
            XCTAssertEqual(SudarshanView.ink(ring: ring, drawn: 1), 1)
            XCTAssertEqual(SudarshanView.ink(ring: ring, drawn: 2), 1)
            XCTAssertEqual(SudarshanView.ink(ring: ring, drawn: -1), 0)
        }
    }

    // MARK: - Labels

    /// A chart with `count` planets in Aries and the rest spread one to a
    /// sign. The Moon's and the Sun's signs turn with `rising`, so as
    /// `rising` runs through the zodiac Aries visits every house of every ring.
    private func crowded(_ count: Int, rising: Int = 4) throws -> SudarshanRings {
        let names = Rashi.englishNames
        let others = ["Taurus", "Gemini", "Cancer", "Virgo", "Libra", "Sagittarius", "Aquarius", "Pisces", "Leo"]
        let planets = ChartPlanet.order.enumerated().map { index, name in
            ChartPlanet(name: name, sign: index < count ? "Aries" : others[index], degree: 10, house: 1,
                        retrograde: false, nakshatra: nil)
        }
        let sign = names[rising % 12]
        let rashi = try XCTUnwrap(Rashi(english: sign))
        let chart = NatalChart(tradition: "vedic", ascendant: .init(sign: sign, degree: 3), planets: planets,
                               moonSign: names[(rising + 5) % 12], sunSign: names[(rising + 7) % 12],
                               ayanamsa: 24, dasha: nil, derived: nil)
            .counted(from: rashi, degree: 3)
        return try XCTUnwrap(SudarshanRings(chart: chart))
    }

    private func square(_ side: CGFloat) -> CGRect { CGRect(x: 0, y: 0, width: side, height: side) }

    /// Every label's turned box is inside its own segment at all four
    /// corners, judged by the segment's path.
    private func assertInside(_ layout: SudarshanLayout, _ rect: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        for label in layout.labels {
            let path = SudarshanGeometry.segment(ring: label.ring, house: label.house, in: rect)
            for corner in label.corners {
                XCTAssertTrue(path.contains(corner), "ring \(label.ring) house \(label.house) \(label.text)", file: file, line: line)
            }
        }
    }

    /// Two convex polygons overlap unless some edge's normal separates them.
    private func overlap(_ a: [CGPoint], _ b: [CGPoint]) -> Bool {
        for polygon in [a, b] {
            for index in polygon.indices {
                let p = polygon[index], q = polygon[(index + 1) % polygon.count]
                let normal = CGPoint(x: q.y - p.y, y: p.x - q.x)
                let pa = a.map { $0.x * normal.x + $0.y * normal.y }
                let pb = b.map { $0.x * normal.x + $0.y * normal.y }
                if pa.max()! <= pb.min()! || pb.max()! <= pa.min()! { return false }
            }
        }
        return true
    }

    private func assertApart(_ layout: SudarshanLayout, file: StaticString = #filePath, line: UInt = #line) {
        for (i, a) in layout.labels.enumerated() {
            for b in layout.labels.dropFirst(i + 1) {
                XCTAssertFalse(overlap(a.corners, b.corners), "\(a.text) and \(b.text) touch", file: file, line: line)
            }
        }
    }

    /// Each segment's planets are drawn, or counted in its "+N", and a "+N"
    /// always has a planet beside it.
    private func assertAccounted(_ layout: SudarshanLayout, _ rings: SudarshanRings, file: StaticString = #filePath, line: UInt = #line) {
        for ring in 0..<3 {
            for house in rings.houses(ring: ring) {
                let here = layout.labels.filter { $0.ring == ring && $0.house == house.number }
                XCTAssertEqual(here.filter { $0.kind == .numeral }.map(\.text), ["\(house.rashi.number)"], file: file, line: line)
                let drawn = here.filter { $0.kind == .planet }.count
                let more = here.first { $0.kind == .more }.map { Int($0.text.dropFirst()) ?? 0 } ?? 0
                XCTAssertEqual(drawn + more, house.planets.count, "ring \(ring) house \(house.number)", file: file, line: line)
                if more > 0 { XCTAssertGreaterThan(drawn, 0, "a count with no planet", file: file, line: line) }
            }
        }
    }

    private func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let ab = CGPoint(x: b.x - a.x, y: b.y - a.y)
        let t = max(0, min(1, ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / (ab.x * ab.x + ab.y * ab.y)))
        return hypot(p.x - a.x - t * ab.x, p.y - a.y - t * ab.y)
    }

    /// The least distance between two boxes that do not overlap.
    private func distance(_ a: [CGPoint], _ b: [CGPoint]) -> CGFloat {
        var least = CGFloat.infinity
        for (from, to) in [(a, b), (b, a)] {
            for p in from {
                for index in to.indices { least = min(least, distance(p, to[index], to[(index + 1) % to.count])) }
            }
        }
        return least
    }

    /// Each box keeps the layout's padding from both circles and both
    /// spokes of its segment, and neighbours keep the gap.
    private func assertClear(_ layout: SudarshanLayout, _ rect: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        let radii = SudarshanGeometry.radii(in: rect)
        let c = SudarshanGeometry.centre(rect)
        let pad = SudarshanLayout.padding - 0.01
        for label in layout.labels {
            let corners = label.corners
            let mid = SudarshanGeometry.angle(house: label.house)
            for p in corners {
                XCTAssertLessThanOrEqual(hypot(p.x - c.x, p.y - c.y), radii[label.ring + 1] - pad, "\(label.text) rim", file: file, line: line)
                for edge in [mid - SudarshanGeometry.span / 2, mid + SudarshanGeometry.span / 2] {
                    let far = SudarshanGeometry.point(angle: edge, radius: radii[3] * 2, in: rect)
                    XCTAssertGreaterThanOrEqual(distance(p, c, far), pad, "\(label.text) spoke", file: file, line: line)
                }
            }
            let inner = corners.indices.map { distance(c, corners[$0], corners[($0 + 1) % 4]) }.min()!
            XCTAssertGreaterThanOrEqual(inner, radii[label.ring] + pad, "\(label.text) hub side", file: file, line: line)
        }
        for (i, a) in layout.labels.enumerated() {
            for b in layout.labels.dropFirst(i + 1) where a.ring == b.ring && a.house == b.house {
                XCTAssertGreaterThanOrEqual(distance(a.corners, b.corners), SudarshanLayout.gap - 0.01,
                                            "\(a.text) and \(b.text)", file: file, line: line)
            }
        }
    }

    private func assertSound(_ rings: SudarshanRings, _ rect: CGRect, script: NameScript = .english,
                             file: StaticString = #filePath, line: UInt = #line) -> SudarshanLayout {
        let layout = SudarshanLayout(rings: rings, script: script, in: rect)
        assertInside(layout, rect, file: file, line: line)
        assertApart(layout, file: file, line: line)
        assertClear(layout, rect, file: file, line: line)
        assertAccounted(layout, rings, file: file, line: line)
        return layout
    }

    func testOneToSixPlanetsInEverySegment() throws {
        for count in 1...6 {
            for rising in 0..<12 {
                _ = assertSound(try crowded(count, rising: rising), square(305))
            }
        }
    }

    func testFourInASignFitEveryRingOnPhoneSizedWheels() throws {
        for side: CGFloat in [290, 305, 320, 350, 390] {
            for rising in 0..<12 {
                let layout = assertSound(try crowded(4, rising: rising), square(side))
                XCTAssertNil(layout.labels.first { $0.kind == .more }, "side \(side)")
                XCTAssertGreaterThanOrEqual(layout.planetSize, SudarshanLayout.floor(side: side))
            }
            XCTAssertTrue(SudarshanLayout.capacity(planetSize: SudarshanLayout.floor(side: side), in: square(side)).allSatisfy { $0 >= 4 },
                          "side \(side)")
        }
    }

    func testSixPlanetsShowWhatFitsAndACount() throws {
        let layout = assertSound(try crowded(6), square(305))
        XCTAssertEqual(layout.planetSize, SudarshanLayout.floor(side: 305))
    }

    func testSixPlanetsAtTwoHundredNinety() throws {
        // Rising Aries: the six sit in house 1 of the inner ring, house 8 of
        // the middle and house 6 of the outer.
        let rings = try crowded(6, rising: 0)
        let layout = assertSound(rings, square(290))
        func here(_ ring: Int) -> [SudarshanLayout.Label] {
            let house = rings.houses(ring: ring).first { $0.planets.count == 6 }!.number
            return layout.labels.filter { $0.ring == ring && $0.house == house && $0.kind != .numeral }
        }
        XCTAssertEqual(here(0).filter { $0.kind == .planet }.count, 3)
        XCTAssertEqual(here(0).filter { $0.kind == .more }.map(\.text), ["+3"])
        XCTAssertEqual(here(1).filter { $0.kind == .planet }.count, 6)
        XCTAssertEqual(here(2).filter { $0.kind == .planet }.count, 6)
    }

    func testATooSmallWheelDrawsTheSignNumbersOnly() throws {
        let layout = SudarshanLayout(rings: try crowded(4), script: .english, in: square(90))
        XCTAssertTrue(layout.labels.allSatisfy { $0.kind == .numeral })
        XCTAssertEqual(layout.labels.count, 36, "every sign number is drawn")
    }

    func testTheLayoutFollowsTheRectsOrigin() throws {
        let rings = try crowded(2)
        let here = SudarshanLayout(rings: rings, script: .english, in: square(300))
        let there = SudarshanLayout(rings: rings, script: .english, in: CGRect(x: 40, y: 25, width: 300, height: 300))
        XCTAssertEqual(there.labels.map { CGPoint(x: $0.center.x - 40, y: $0.center.y - 25) }.map { [Double($0.x), Double($0.y)] }
                        .map { $0.map { ($0 * 1000).rounded() } },
                       here.labels.map { [Double($0.center.x), Double($0.center.y)] }.map { $0.map { ($0 * 1000).rounded() } })
        XCTAssertNotEqual(SudarshanLayout.Key(rings: rings, rect: square(300), script: .english),
                          SudarshanLayout.Key(rings: rings, rect: CGRect(x: 40, y: 25, width: 300, height: 300), script: .english))
    }

    func testANonSquareRect() throws {
        _ = assertSound(try crowded(3), CGRect(x: 10, y: 40, width: 500, height: 330))
    }

    func testOnePlanetSizeAndOneNumeralSize() throws {
        for rings in [try crowded(1), try crowded(4), try XCTUnwrap(SudarshanRings(chart: KundliSnapshotTests.shotChart))] {
            let layout = SudarshanLayout(rings: rings, script: .english, in: square(320))
            XCTAssertEqual(Set(layout.labels.filter { $0.kind != .numeral }.map(\.size)), [layout.planetSize])
            XCTAssertEqual(Set(layout.labels.filter { $0.kind == .numeral }.map(\.size)), [layout.numeralSize])
            XCTAssertGreaterThanOrEqual(layout.planetSize, SudarshanLayout.floor(side: 320))
            XCTAssertLessThanOrEqual(layout.planetSize, SudarshanLayout.cap(side: 320))
        }
        XCTAssertEqual(SudarshanLayout(rings: try crowded(1), script: .english, in: square(320)).numeralSize,
                       SudarshanLayout(rings: try crowded(6), script: .english, in: square(320)).numeralSize)
    }

    /// A label's centre turned back to twelve o'clock: across the segment
    /// (right is positive) and out from the centre.
    private func unturned(_ label: SudarshanLayout.Label, in rect: CGRect) -> [Double] {
        let c = SudarshanGeometry.centre(rect)
        let a = SudarshanGeometry.angle(house: label.house)
        let dx = label.center.x - c.x, dy = label.center.y - c.y
        // Turn clockwise on screen by `a`.
        let x = dx * cos(a) - dy * sin(a), y = dx * sin(a) + dy * cos(a)
        return [Double(x), Double(-y)]
    }

    /// A segment's places at twelve o'clock, out from the centre then left
    /// to right, to a hundredth of a point.
    private func places(_ layout: SudarshanLayout, ring: Int, house: Int, in rect: CGRect) -> [[Double]] {
        layout.labels.filter { $0.ring == ring && $0.house == house }.map { unturned($0, in: rect) }
            .sorted { abs($0[1] - $1[1]) > 0.01 ? $0[1] < $1[1] : $0[0] < $1[0] }
    }

    private func assertSamePlaces(_ a: [[Double]], _ b: [[Double]], _ message: String,
                                  file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.count, b.count, message, file: file, line: line)
        for (p, q) in zip(a, b) {
            XCTAssertEqual(p[0], q[0], accuracy: 0.01, message, file: file, line: line)
            XCTAssertEqual(p[1], q[1], accuracy: 0.01, message, file: file, line: line)
        }
    }

    /// How far a label is turned from the twelve o'clock layout: 0, or a
    /// half turn in the lower half.
    private func extraTurn(_ label: SudarshanLayout.Label) -> Double {
        let t = label.angle + SudarshanGeometry.angle(house: label.house)
        return abs(Double(atan2(sin(t), cos(t))) * 1000).rounded() / 1000
    }

    func testEverySegmentIsTheTopSegmentTurned() throws {
        let rect = square(320)
        for count in 1...6 {
            let layouts = try (0..<12).map { SudarshanLayout(rings: try crowded(count, rising: $0), script: .english, in: rect) }
            let rings = try (0..<12).map { try crowded(count, rising: $0) }
            XCTAssertEqual(Set(layouts.map(\.planetSize)).count, 1)
            for ring in 0..<3 {
                // Where the crowded sign sits in this ring, for each rising.
                let homes = rings.map { $0.houses(ring: ring).first { $0.planets.count == count }!.number }
                let top = try XCTUnwrap(homes.firstIndex(of: 1))
                let expected = places(layouts[top], ring: ring, house: 1, in: rect)
                XCTAssertGreaterThan(expected.count, 1)
                for (rising, house) in homes.enumerated() {
                    let here = layouts[rising].labels.filter { $0.ring == ring && $0.house == house }
                    assertSamePlaces(places(layouts[rising], ring: ring, house: house, in: rect), expected, "ring \(ring), \(count) in house \(house)")
                    let flipped = (5...9).contains(house)
                    XCTAssertEqual(Set(here.map(extraTurn)), [flipped ? Double((Double.pi * 1000).rounded() / 1000) : 0],
                                   "ring \(ring) house \(house)")
                }
            }
        }
    }

    func testNothingIsUpsideDown() throws {
        let layout = SudarshanLayout(rings: try crowded(3), script: .english, in: square(320))
        for label in layout.labels {
            let turn = atan2(sin(label.angle), cos(label.angle))
            XCTAssertLessThanOrEqual(abs(turn), .pi / 2 + 1e-9, "\(label.text) in house \(label.house)")
        }
    }

    /// A label's place as its reader sees it: how far down, then how far
    /// along, in the label's own orientation.
    private func reading(_ label: SudarshanLayout.Label) -> (down: Double, along: Double) {
        let c = cos(label.angle), s = sin(label.angle)
        let along = label.center.x * c + label.center.y * s
        let down = -label.center.x * s + label.center.y * c
        return ((Double(down) * 100).rounded() / 100, Double(along))
    }

    /// Within a segment the planets read top to bottom, then left to right,
    /// in the diamond's order, with any count last: above and below the
    /// middle of the wheel and at three and nine o'clock.
    func testASegmentReadsInPlanetOrder() throws {
        let rect = square(320)
        let order = ChartPlanet.order.map { ChartPlanet(name: $0, sign: "", degree: 0, house: 0, retrograde: false, nakshatra: nil).chartLabel(in: .english) }
        // Rising r puts the crowded Aries in inner house (12 - r) % 12 + 1.
        for (rising, house) in [(0, 1), (2, 11), (9, 4), (3, 10), (6, 7), (8, 5)] {
            for count in 3...6 {
                let layout = SudarshanLayout(rings: try crowded(count, rising: rising), script: .english, in: rect)
                let here = layout.labels.filter { $0.ring == 0 && $0.house == house && $0.kind != .numeral }
                let read = here.sorted { a, b in
                    let x = reading(a), y = reading(b)
                    return x.down != y.down ? x.down < y.down : x.along < y.along
                }
                let planets = read.filter { $0.kind == .planet }.map(\.text)
                XCTAssertEqual(planets, Array(order.prefix(planets.count)), "\(count) in house \(house)")
                if let more = read.firstIndex(where: { $0.kind == .more }) {
                    XCTAssertEqual(more, read.count - 1, "the count reads last in house \(house)")
                }
                // The number stays on the rim side: above the planets in the
                // upper half, below them in the turned lower half.
                let number = try XCTUnwrap(layout.labels.first { $0.ring == 0 && $0.house == house && $0.kind == .numeral })
                let below = (5...9).contains(house)
                XCTAssertTrue(here.allSatisfy { (reading($0).down > reading(number).down) != below }, "house \(house)")
            }
        }
    }

    /// A row that holds fewer than it could spreads them, up to half a box
    /// apart, and never closer than a full row.
    func testARowWithRoomSpreadsOut() throws {
        let rect = square(320)
        let place = SudarshanLayout.place(size: SudarshanLayout.floor(side: 320))
        let grid = SudarshanLayout.grid(ring: 2, planetSize: SudarshanLayout.floor(side: 320),
                                        numeralSize: SudarshanLayout.numeral(side: 320), in: rect)
        let row = try XCTUnwrap(grid.rows.first)
        XCTAssertGreaterThanOrEqual(row.places, 3)
        let full = place.width + SudarshanLayout.gap
        XCTAssertGreaterThan(row.step(for: 2), full)
        XCTAssertLessThanOrEqual(row.step(for: 2), place.width * 1.5 + 0.01)
        for k in 1...row.places { XCTAssertGreaterThanOrEqual(row.step(for: k), full - 0.01) }
    }

    func testTheSameSlotsInEveryLanguage() throws {
        let rect = square(320)
        let rings = try XCTUnwrap(SudarshanRings(chart: KundliSnapshotTests.shotChart))
        let english = SudarshanLayout(rings: rings, script: .english, in: rect)
        for script in [NameScript.hindi, .gujarati] {
            let other = assertSound(rings, rect, script: script)
            XCTAssertEqual(other.planetSize, english.planetSize, "\(script)")
            XCTAssertEqual(other.labels.map(\.center), english.labels.map(\.center), "\(script)")
        }
    }

    func testTheAppFixtureDrawsEveryPlanet() throws {
        let rings = try XCTUnwrap(SudarshanRings(chart: try fixture().chart))
        for side: CGFloat in [290, 305, 320] {
            let layout = assertSound(rings, square(side))
            XCTAssertNil(layout.labels.first { $0.kind == .more })
        }
    }

    private func fixture() throws -> ChartSet {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try JSONDecoder().decode(ChartSet.self, from: Data(contentsOf: root.appendingPathComponent("lib/charts/fixtures/chart-set.json")))
    }

    // MARK: - Words

    func testAHouseReadThreeWays() throws {
        let rings = try rings()
        try inLanguage("en") {
            let lines = SudarshanWords.lines(rings, house: 1, script: .english)
            XCTAssertEqual(lines.map(\.from), ["From the Lagna", "From the Moon", "From the Sun"])
            XCTAssertEqual(lines.map(\.sign), ["Aries", "Scorpio", "Leo"])
            XCTAssertEqual(lines.map(\.planets), [["Mars"], ["Moon"], ["Sun"]])
            XCTAssertEqual(SudarshanWords.spoken(rings, house: 1, script: .english),
                           "House 1. From the Lagna: Aries, Mars. From the Moon: Scorpio, Moon. From the Sun: Leo, Sun.")
            // House 4: Cancer from the Lagna, Aquarius from the Moon, Scorpio (the Moon) from the Sun.
            XCTAssertEqual(SudarshanWords.spoken(rings, house: 4, script: .english),
                           "House 4. From the Lagna: Cancer, No planets. From the Moon: Aquarius, No planets. From the Sun: Scorpio, Moon.")
            XCTAssertEqual(try XCTUnwrap(SudarshanWords.lines(rings, house: 4, script: .english).first).planets, [])
        }
    }

    func testWordsInHindi() throws {
        let rings = try rings()
        inLanguage("hi") {
            let lines = SudarshanWords.lines(rings, house: 1, script: .hindi)
            XCTAssertEqual(lines.map(\.from), ["लग्न से", "चंद्र से", "सूर्य से"])
            XCTAssertEqual(lines.map(\.sign), ["मेष", "वृश्चिक", "सिंह"])
            XCTAssertEqual(lines.map(\.planets), [["मंगल"], ["चंद्र"], ["सूर्य"]])
            XCTAssertEqual(SudarshanWords.none, "कोई ग्रह नहीं")
            XCTAssertEqual(SudarshanWords.legend, "भीतरी चक्र लग्न से, बीच वाला चंद्र से, बाहरी सूर्य से।")
            let spoken = SudarshanWords.spoken(rings, house: 1, script: .hindi)
            XCTAssertEqual(spoken, "भाव 1। लग्न से: मेष, मंगल। चंद्र से: वृश्चिक, चंद्र। सूर्य से: सिंह, सूर्य।")
            XCTAssertFalse(spoken.contains("."))
        }
    }

    func testGujaratiPunctuatesItself() throws {
        let rings = try rings()
        inLanguage("gu") {
            XCTAssertTrue(SudarshanWords.spoken(rings, house: 1, script: .gujarati).hasPrefix("ભાવ 1."))
        }
    }

    func testRingsAreInnerLagnaMiddleMoonOuterSun() throws {
        let rings = try rings()
        XCTAssertEqual(rings.houses(ring: 0).first?.rashi, .mesha)
        XCTAssertEqual(rings.houses(ring: 1).first?.rashi, .vrishchika)
        XCTAssertEqual(rings.houses(ring: 2).first?.rashi, .simha)
    }

    // MARK: - Pictures

    @MainActor
    func testTheWheelDrawsSomething() throws {
        let view = SudarshanView(rings: try rings(), selectedHouse: .constant(nil), script: .english)
            .wheel
            .frame(width: 300, height: 300)
            .background(Theme.bg)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let png = try XCTUnwrap(renderer.uiImage?.pngData())
        XCTAssertGreaterThan(png.count, 2_000)
    }

    /// Writes PNGs into `CHART_SHOTS_DIR`; does nothing without it. The
    /// invented chart has four planets in Gemini, so each ring carries one
    /// full segment.
    @MainActor
    func testWritesPicturesWhenAsked() async throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        let chart = KundliSnapshotTests.shotChart
        let rings = try XCTUnwrap(SudarshanRings(chart: chart))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { throw URLError(.notConnectedToInternet) })
        func page(_ chart: NatalChart = chart, key: Bool = false) -> some View {
            ChartScreen(id: .sudarshan, chart: chart, store: store, script: .followingLanguage, keyStartsOpen: key).page
                .fixedSize(horizontal: false, vertical: true)
        }
        func wheel(_ rings: SudarshanRings, _ selected: Int? = nil) -> some View {
            SudarshanView(rings: rings, selectedHouse: .constant(selected), script: .english).wheel
        }
        let four = try crowded(4)
        let fixtureRings = try XCTUnwrap(SudarshanRings(chart: try fixture().chart))
        try inLanguage("en") {
            try KundliSnapshotTests.shoot("sudarshan.png", width: 390, page())
            try KundliSnapshotTests.shoot("sudarshan-305.png", width: 305, wheel(four))
            try KundliSnapshotTests.shoot("sudarshan-320.png", width: 320, wheel(four))
            try KundliSnapshotTests.shoot("sudarshan-selected.png", width: 320, wheel(rings, 3))
            try KundliSnapshotTests.shoot("sudarshan-fixture-305.png", width: 305, wheel(fixtureRings))
            try KundliSnapshotTests.shoot("sudarshan-six-305.png", width: 305, wheel(try crowded(6)))
            try KundliSnapshotTests.shoot("sudarshan-sheet.png", width: 390,
                SudarshanHouseSheet(rings: rings, house: 3, script: .english).details)
        }
        try inLanguage("hi") {
            try KundliSnapshotTests.shoot("sudarshan-hi.png", width: 390, page())
        }
        try inLanguage("gu") {
            try KundliSnapshotTests.shoot("sudarshan-gu.png", width: 390, page())
        }
    }
}
