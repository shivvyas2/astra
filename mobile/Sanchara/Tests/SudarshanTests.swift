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

    /// At 320 points, the smallest phone, every segment of the invented chart
    /// with four planets in one sign holds its labels inside its lines, and
    /// no two labels touch.
    func testLabelsFitInsideTheirSegmentsAtThreeHundredTwenty() throws {
        let rings = try XCTUnwrap(SudarshanRings(chart: KundliSnapshotTests.shotChart))
        let rect = CGRect(x: 0, y: 0, width: 320, height: 320)
        // The view's cap at this size: 0.036 of the side, as the diamond's.
        let plan = SudarshanLabels(rings: rings, script: .english, in: rect,
                                   planetSize: 11.5, numeralSize: 11, allowsFullNames: true)
        XCTAssertTrue(plan.fits)
        XCTAssertFalse(plan.full, "full names cannot fit the inner ring at this size")
        XCTAssertEqual(plan.segments.count, 36)
        for segment in plan.segments {
            XCTAssertEqual(segment.labels.count, 1 + rings.houses(ring: segment.ring)[segment.house - 1].planets.count)
            for label in segment.labels {
                XCTAssertTrue(SudarshanGeometry.holds(label.frame, ring: segment.ring, house: segment.house,
                                                      padding: SudarshanLabels.padding, in: rect),
                              "ring \(segment.ring) house \(segment.house) \(label.text)")
            }
            for (i, a) in segment.labels.enumerated() {
                for b in segment.labels.dropFirst(i + 1) {
                    XCTAssertFalse(a.frame.intersects(b.frame), "\(a.text) and \(b.text) overlap")
                }
            }
        }
        // Gemini holds four planets: house 11 from the Lagna, 8 from the Moon, 3 from the Sun.
        let fullest = plan.segments.filter { $0.labels.count == 5 }.map { [$0.ring, $0.house] }
        XCTAssertEqual(fullest.sorted { $0.lexicographicallyPrecedes($1) }, [[0, 11], [1, 8], [2, 3]])
        // They write smaller than the rest, as a crowded house in the diamond
        // does, but never below 7 points; a sparse segment keeps the cap.
        let crowded = plan.segments.filter { $0.labels.count == 5 }.map(\.planetSize)
        XCTAssertGreaterThanOrEqual(crowded.min() ?? 0, 7)
        XCTAssertEqual(plan.segments.first { $0.ring == 0 && $0.house == 1 }?.planetSize, 11.5)
        for script in [NameScript.hindi, .gujarati, .sanskrit] {
            XCTAssertTrue(SudarshanLabels(rings: rings, script: script, in: rect, planetSize: 11.5, numeralSize: 11,
                                          allowsFullNames: true).fits, "\(script)")
        }
    }

    func testFullNamesWhenTheWheelIsLarge() throws {
        let rings = try rings()
        let plan = SudarshanLabels(rings: rings, script: .english, in: CGRect(x: 0, y: 0, width: 900, height: 900),
                                   planetSize: 15, numeralSize: 11, allowsFullNames: true)
        XCTAssertTrue(plan.fits)
        XCTAssertTrue(plan.full)
        XCTAssertTrue(plan.segments.flatMap(\.labels).map(\.text).contains("Saturn"))
        let noFull = SudarshanLabels(rings: rings, script: .english, in: CGRect(x: 0, y: 0, width: 900, height: 900),
                                     planetSize: 15, numeralSize: 11, allowsFullNames: false)
        XCTAssertFalse(noFull.full)
        XCTAssertTrue(noFull.segments.flatMap(\.labels).map(\.text).contains("Sa"))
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
        func page() -> some View {
            ChartScreen(id: .sudarshan, chart: chart, store: store, script: .followingLanguage).page
                .fixedSize(horizontal: false, vertical: true)
        }
        try inLanguage("en") {
            try KundliSnapshotTests.shoot("sudarshan.png", width: 390, page())
            try KundliSnapshotTests.shoot("sudarshan-selected.png", width: 390,
                SudarshanView(rings: rings, selectedHouse: .constant(3), script: .english).padding(20))
            // House 3: Saturn from the Lagna, nothing from the Moon, four planets from the Sun.
            try KundliSnapshotTests.shoot("sudarshan-sheet.png", width: 390,
                SudarshanHouseSheet(rings: rings, house: 3, script: .english).details)
            try KundliSnapshotTests.shoot("sudarshan-320.png", width: 320,
                SudarshanView(rings: rings, selectedHouse: .constant(nil), script: .english).wheel)
            try KundliSnapshotTests.shoot("sudarshan-ax3.png", width: 390,
                page().environment(\.dynamicTypeSize, .accessibility3))
        }
        try inLanguage("hi") {
            try KundliSnapshotTests.shoot("sudarshan-hi.png", width: 390, page())
        }
    }
}
