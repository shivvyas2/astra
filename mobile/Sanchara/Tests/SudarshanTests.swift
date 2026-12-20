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
    /// sign, risen in `rising`, so Aries falls in a different house of each
    /// ring as `rising` turns.
    private func crowded(_ count: Int, rising: String = "Leo", moon: String = "Scorpio", sun: String = "Capricorn") throws -> SudarshanRings {
        let others = ["Taurus", "Gemini", "Cancer", "Virgo", "Libra", "Sagittarius", "Aquarius", "Pisces", "Leo"]
        let planets = ChartPlanet.order.enumerated().map { index, name in
            ChartPlanet(name: name, sign: index < count ? "Aries" : others[index], degree: 10, house: 1,
                        retrograde: false, nakshatra: nil)
        }
        let rashi = try XCTUnwrap(Rashi(english: rising))
        let chart = NatalChart(tradition: "vedic", ascendant: .init(sign: rising, degree: 3), planets: planets,
                               moonSign: moon, sunSign: sun, ayanamsa: 24, dasha: nil, derived: nil)
            .counted(from: rashi, degree: 3)
        return try XCTUnwrap(SudarshanRings(chart: chart))
    }

    /// Every label's upright frame is inside its own segment at all four
    /// corners, judged by the segment's path, not by the layout's own test.
    private func assertInside(_ layout: SudarshanLayout, _ rect: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        for label in layout.labels {
            let path = SudarshanGeometry.segment(ring: label.ring, house: label.house, in: rect)
            let f = label.frame
            for corner in [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                           CGPoint(x: f.minX, y: f.maxY), CGPoint(x: f.maxX, y: f.maxY)] {
                XCTAssertTrue(path.contains(corner), "ring \(label.ring) house \(label.house) \(label.text)", file: file, line: line)
            }
        }
    }

    private func assertApart(_ layout: SudarshanLayout, file: StaticString = #filePath, line: UInt = #line) {
        for (i, a) in layout.labels.enumerated() {
            for b in layout.labels.dropFirst(i + 1) {
                XCTAssertFalse(a.frame.intersects(b.frame), "\(a.text) and \(b.text) touch", file: file, line: line)
            }
        }
    }

    /// Each segment's planets are drawn, or counted in its "+N".
    private func assertAccounted(_ layout: SudarshanLayout, _ rings: SudarshanRings, file: StaticString = #filePath, line: UInt = #line) {
        for ring in 0..<3 {
            for house in rings.houses(ring: ring) {
                let here = layout.labels.filter { $0.ring == ring && $0.house == house.number }
                XCTAssertEqual(here.filter { $0.kind == .numeral }.map(\.text), ["\(house.rashi.number)"], file: file, line: line)
                let drawn = here.filter { $0.kind == .planet }.count
                let more = here.first { $0.kind == .more }.map { Int($0.text.dropFirst()) ?? 0 } ?? 0
                XCTAssertEqual(drawn + more, house.planets.count, "ring \(ring) house \(house.number)", file: file, line: line)
            }
        }
    }

    private let wheel320 = CGRect(x: 0, y: 0, width: 320, height: 320)

    func testOneToFourPlanetsInASignStayInsideTheirSegments() throws {
        for count in 1...4 {
            for rising in Rashi.englishNames {
                let rings = try crowded(count, rising: rising)
                let layout = SudarshanLayout(rings: rings, script: .english, in: wheel320)
                assertInside(layout, wheel320)
                assertApart(layout)
                assertAccounted(layout, rings)
            }
        }
    }

    func testSixPlanetsInASign() throws {
        let rings = try crowded(6)
        let layout = SudarshanLayout(rings: rings, script: .english, in: wheel320)
        assertInside(layout, wheel320)
        assertApart(layout)
        assertAccounted(layout, rings)
        XCTAssertEqual(layout.planetSize, SudarshanLayout.floor(side: 320))
    }

    func testANonSquareRect() throws {
        let rect = CGRect(x: 10, y: 40, width: 500, height: 360)
        let rings = try crowded(3)
        let layout = SudarshanLayout(rings: rings, script: .english, in: rect)
        assertInside(layout, rect)
        assertApart(layout)
        assertAccounted(layout, rings)
    }

    /// What one sign can hold in each ring at the floor on a 320-point wheel.
    func testWhatASignHoldsAtTheFloor() throws {
        let capacity = SudarshanLayout.capacity(planetSize: SudarshanLayout.floor(side: 320), in: wheel320)
        XCTAssertEqual(capacity, [2, 2, 4])
        // Four in the outer ring draw every planet; four in the inner ring
        // show what fits and a count.
        let four = SudarshanLayout(rings: try crowded(4, rising: "Leo", moon: "Leo", sun: "Aries"), script: .english, in: wheel320)
        XCTAssertNil(four.labels.first { $0.kind == .more && $0.ring == 2 })
        XCTAssertEqual(four.labels.first { $0.kind == .more && $0.ring == 0 }?.text, "+3")
    }

    func testOnePlanetSizeAndOneNumeralSize() throws {
        for rings in [try crowded(1), try crowded(4), try XCTUnwrap(SudarshanRings(chart: KundliSnapshotTests.shotChart))] {
            let layout = SudarshanLayout(rings: rings, script: .english, in: wheel320)
            XCTAssertEqual(Set(layout.labels.filter { $0.kind != .numeral }.map(\.size)), [layout.planetSize])
            XCTAssertEqual(Set(layout.labels.filter { $0.kind == .numeral }.map(\.size)), [layout.numeralSize])
            XCTAssertGreaterThanOrEqual(layout.planetSize, SudarshanLayout.floor(side: 320))
            XCTAssertLessThanOrEqual(layout.planetSize, 320 * 0.036)
        }
        // The sign numbers keep their size when the planets shrink.
        XCTAssertEqual(SudarshanLayout(rings: try crowded(1), script: .english, in: wheel320).numeralSize,
                       SudarshanLayout(rings: try crowded(6), script: .english, in: wheel320).numeralSize)
    }

    /// Where each label sits, relative to its segment: distance from the
    /// centre and angle from the segment's mid-angle.
    private func slots(_ layout: SudarshanLayout, ring: Int, house: Int, in rect: CGRect) -> [[Double]] {
        layout.labels.filter { $0.ring == ring && $0.house == house }.map { label in
            let polar = SudarshanGeometry.polar(CGPoint(x: label.frame.midX, y: label.frame.midY), in: rect)
            var offset = polar.angle - SudarshanGeometry.angle(house: house)
            if offset > .pi { offset -= 2 * .pi }
            if offset < -.pi { offset += 2 * .pi }
            return [Double(polar.radius * 100).rounded() / 100, Double(offset * 10_000).rounded() / 10_000]
        }
    }

    func testSegmentsWithTheSameCountLookTheSame() throws {
        // Two planets in Aries, rising Leo: Aries is house 9 of the inner
        // ring; rising Aries puts the same two in house 1.
        let a = SudarshanLayout(rings: try crowded(2, rising: "Leo"), script: .english, in: wheel320)
        let b = SudarshanLayout(rings: try crowded(2, rising: "Aries"), script: .english, in: wheel320)
        XCTAssertEqual(a.planetSize, b.planetSize)
        XCTAssertEqual(slots(a, ring: 0, house: 9, in: wheel320), slots(b, ring: 0, house: 1, in: wheel320))
        XCTAssertEqual(slots(a, ring: 0, house: 9, in: wheel320).count, 3)
        // Every empty segment of a ring holds its number in the same place.
        let empties = Set((1...12).filter { house in a.labels.filter { $0.ring == 1 && $0.house == house }.count == 1 }
            .map { slots(a, ring: 1, house: $0, in: wheel320) })
        XCTAssertEqual(empties.count, 1)
    }

    func testTheSameSlotsInEveryLanguage() throws {
        let rings = try XCTUnwrap(SudarshanRings(chart: KundliSnapshotTests.shotChart))
        let english = SudarshanLayout(rings: rings, script: .english, in: wheel320)
        for script in [NameScript.hindi, .gujarati] {
            let other = SudarshanLayout(rings: rings, script: script, in: wheel320)
            XCTAssertEqual(other.planetSize, english.planetSize, "\(script)")
            for ring in 0..<3 {
                for house in 1...12 {
                    XCTAssertEqual(slots(other, ring: ring, house: house, in: wheel320),
                                   slots(english, ring: ring, house: house, in: wheel320), "\(script) \(ring) \(house)")
                }
            }
            assertInside(other, wheel320)
            assertApart(other)
        }
    }

    func testOnePlanetSitsOnTheMidAngle() throws {
        let layout = SudarshanLayout(rings: try crowded(1), script: .english, in: wheel320)
        for ring in 0..<3 {
            for house in 1...12 {
                for slot in slots(layout, ring: ring, house: house, in: wheel320) {
                    XCTAssertEqual(slot[1], 0, accuracy: 1e-3, "ring \(ring) house \(house)")
                }
            }
        }
    }

    func testTheAppFixtureDrawsEveryPlanet() throws {
        let set = try fixture()
        let rings = try XCTUnwrap(SudarshanRings(chart: set.chart))
        let layout = SudarshanLayout(rings: rings, script: .english, in: wheel320)
        XCTAssertNil(layout.labels.first { $0.kind == .more })
        assertInside(layout, wheel320)
        assertApart(layout)
        assertAccounted(layout, rings)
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
        let fixtureRings = try XCTUnwrap(SudarshanRings(chart: try fixture().chart))
        try inLanguage("en") {
            try KundliSnapshotTests.shoot("sudarshan.png", width: 390, page())
            try KundliSnapshotTests.shoot("sudarshan-key.png", width: 390, page(key: true))
            try KundliSnapshotTests.shoot("sudarshan-320.png", width: 320, wheel(rings))
            try KundliSnapshotTests.shoot("sudarshan-selected.png", width: 320, wheel(rings, 3))
            try KundliSnapshotTests.shoot("sudarshan-fixture-320.png", width: 320, wheel(fixtureRings))
            try KundliSnapshotTests.shoot("sudarshan-five-320.png", width: 320, wheel(try crowded(5)))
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
