import XCTest
import SwiftUI
@testable import Sanchara

@MainActor
final class ChartTravelTests: XCTestCase {
    private func planet(_ name: String, _ sign: String, house: Int, retrograde: Bool = false) -> ChartPlanet {
        ChartPlanet(name: name, sign: sign, degree: 10, house: house, retrograde: retrograde, nakshatra: nil)
    }

    private func chart(_ ascendant: String, _ planets: [ChartPlanet]) -> NatalChart {
        NatalChart(tradition: "vedic", ascendant: .init(sign: ascendant, degree: 10), planets: planets,
                   moonSign: "Aries", sunSign: "Aries", ayanamsa: nil, dasha: nil, derived: nil)
    }

    /// Listed out of the traditional order on purpose.
    private var leaving: NatalChart {
        chart("Aries", [planet("Ketu", "Libra", house: 7), planet("Moon", "Taurus", house: 2),
                        planet("Sun", "Aries", house: 1), planet("Mars", "Leo", house: 5)])
    }

    private var opening: NatalChart {
        chart("Aries", [planet("Mars", "Virgo", house: 6), planet("Sun", "Aries", house: 1),
                        planet("Ketu", "Libra", house: 7), planet("Moon", "Cancer", house: 4)])
    }

    // MARK: - Moves

    func testMovesFollowTheTraditionalOrder() {
        let moves = ChartTravel.moves(from: leaving, to: opening)
        XCTAssertEqual(moves.map(\.planet), ["Sun", "Moon", "Mars", "Ketu"])
        XCTAssertEqual(moves[1], ChartMove(planet: "Moon", from: 2, to: 4))
        XCTAssertEqual(moves[2], ChartMove(planet: "Mars", from: 5, to: 6))
    }

    func testAPlanetInTheSameHouseStays() {
        let moves = ChartTravel.moves(from: leaving, to: opening)
        XCTAssertEqual(moves.filter(\.stays).map(\.planet), ["Sun", "Ketu"])
    }

    // MARK: - Where a planet is

    func testAMoveStartsAtTheHouseItLeavesAndEndsAtTheOneItOpens() {
        let rect = CGRect(x: 20, y: 40, width: 300, height: 300)
        let move = ChartMove(planet: "Moon", from: 2, to: 4)
        let start = KundliGeometry.labelAnchor(house: 2), end = KundliGeometry.labelAnchor(house: 4)
        let at0 = ChartTravel.point(for: move, progress: 0, in: rect)
        let at1 = ChartTravel.point(for: move, progress: 1, in: rect)
        XCTAssertEqual(at0.x, 20 + start.x * 300, accuracy: 0.001)
        XCTAssertEqual(at0.y, 40 + start.y * 300, accuracy: 0.001)
        XCTAssertEqual(at1.x, 20 + end.x * 300, accuracy: 0.001)
        XCTAssertEqual(at1.y, 40 + end.y * 300, accuracy: 0.001)
    }

    func testAPlanetThatStaysDoesNotMove() {
        let rect = CGRect(x: 0, y: 0, width: 300, height: 300)
        let move = ChartMove(planet: "Sun", from: 1, to: 1)
        let anchor = ChartTravel.point(for: move, progress: 0, in: rect)
        for progress in [0.25, 0.5, 0.75, 1] {
            XCTAssertEqual(ChartTravel.point(for: move, progress: progress, in: rect), anchor)
        }
    }

    // MARK: - When

    func testTheLastPlanetStartsLateAndEveryPlanetIsHomeAtTheEnd() {
        XCTAssertEqual(ChartTravel.progress(of: 8, count: 9, at: ChartTravel.stagger * 8), 0)
        XCTAssertEqual(ChartTravel.progress(of: 8, count: 9, at: ChartTravel.duration), 1)
        for index in 0..<9 {
            XCTAssertEqual(ChartTravel.progress(of: index, count: 9, at: ChartTravel.duration), 1)
            XCTAssertEqual(ChartTravel.progress(of: index, count: 9, at: -1), 0)
        }
    }

    func testProgressOnlyEverGrows() {
        var last = 0.0
        for step in 0...60 {
            let now = ChartTravel.progress(of: 3, count: 9, at: Double(step) * 0.01)
            XCTAssertGreaterThanOrEqual(now, last)
            XCTAssertLessThanOrEqual(now, 1)
            last = now
        }
    }

    func testTheEasingIsTheAppsOwn() {
        // cubic-bezier(0.22, 1, 0.36, 1): well past halfway by a third of the time.
        XCTAssertEqual(ChartTravel.ease(0), 0, accuracy: 0.0001)
        XCTAssertEqual(ChartTravel.ease(1), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(ChartTravel.ease(0.33), 0.7)
    }

    // MARK: - Once per person

    func testTheSudarshanWheelDrawsItselfOncePerPerson() throws {
        try XCTSkipIf(Theme.reducesMotion, "Reduce Motion is on in this simulator")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "chart-travel-tests"))
        defaults.removePersistentDomain(forName: "chart-travel-tests")
        MotionGate.resetForTests()
        let key = ChartTravel.sudarshanKey(for: leaving)
        XCTAssertEqual(key, "sudarshan." + KundliReveal.key(for: leaving))
        XCTAssertTrue(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
        MotionGate.recordPlayed(key, .onceEver, defaults: defaults)
        XCTAssertFalse(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
        // A second person's wheel still draws itself.
        XCTAssertTrue(MotionGate.shouldPlay(ChartTravel.sudarshanKey(for: opening), .onceEver, defaults: defaults))
    }

    func testAshtakavargaCountsOncePerPerson() throws {
        try XCTSkipIf(Theme.reducesMotion, "Reduce Motion is on in this simulator")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "chart-travel-tests"))
        defaults.removePersistentDomain(forName: "chart-travel-tests")
        let key = ChartTravel.ashtakavargaKey(for: leaving)
        XCTAssertEqual(key, "ashtakavarga." + KundliReveal.key(for: leaving))
        XCTAssertTrue(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
        MotionGate.recordPlayed(key, .onceEver, defaults: defaults)
        XCTAssertFalse(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
    }

    // MARK: - Pictures

    private func fixture() throws -> ChartSet {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try JSONDecoder().decode(ChartSet.self, from: Data(contentsOf: root.appendingPathComponent("lib/charts/fixtures/chart-set.json")))
    }

    /// The birth chart giving way to the Navamsa, as the Charts tab's switch plays it.
    private func navamsaLeg(fades: Bool = false) throws -> (leg: ChartLeg, to: ChartReading) {
        let set = try fixture()
        let birth = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        let navamsa = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        let leg = ChartLeg(from: ChartStop(id: .birth, chart: birth.chart, marks: birth.marks),
                           to: ChartStop(id: navamsa.id, chart: navamsa.chart, marks: navamsa.marks),
                           script: .english, fades: fades)
        return (leg, navamsa)
    }

    /// One frame: the chart being opened with its labels hidden, and the
    /// travel drawn over it at `t`, as `ChartTravelHost` lays them.
    private func frame(_ leg: ChartLeg, _ to: ChartReading, at t: Double) -> some View {
        KundliChartView(chart: to.chart, selected: .constant(nil), marks: to.marks)
            .environment(\.chartPlanetsHidden, true)
            .overlay {
                Canvas { context, size in
                    ChartTravel.draw(leg, glyphSize: 15, numeralSize: 11, in: context, size: size, at: t)
                }
            }
    }

    private func pixels<V: View>(_ view: V) throws -> [UInt8] {
        let renderer = ImageRenderer(content: view.frame(width: 320, height: 320).background(Theme.bg))
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.cgImage)
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }

    /// Once the travel is over, what it draws is what the chart draws with
    /// no motion at all: the labels land on their own places.
    func testASettledTravelIsTheChartAtRest() throws {
        let (leg, to) = try navamsaLeg()
        let settled = try pixels(frame(leg, to, at: 10))
        let still = try pixels(KundliChartView(chart: to.chart, selected: .constant(nil), marks: to.marks))
        XCTAssertEqual(settled.count, still.count)
        var differing = 0
        for index in stride(from: 0, to: settled.count, by: 4) {
            let gap = (0..<3).map { abs(Int(settled[index + $0]) - Int(still[index + $0])) }.max() ?? 0
            if gap > 48 { differing += 1 }
        }
        // Measured at 0 pixels; a little room for text drawn in a canvas and
        // in a view rounding a glyph edge apart on another iOS.
        XCTAssertLessThan(Double(differing) / Double(settled.count / 4), 0.0005, "\(differing) pixels differ")
        // And it drew labels at all: hidden labels alone would differ widely.
        let bare = try pixels(KundliChartView(chart: to.chart, selected: .constant(nil), marks: to.marks)
            .environment(\.chartPlanetsHidden, true))
        let missing = stride(from: 0, to: bare.count, by: 4).filter { index in
            (0..<3).contains { abs(Int(bare[index + $0]) - Int(still[index + $0])) > 48 }
        }.count
        XCTAssertGreaterThan(missing, 1_000)
        XCTAssertGreaterThan(missing, differing * 10)
    }

    /// Writes frame strips into `CHART_SHOTS_DIR`; does nothing without it.
    func testWritesPicturesWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        let (leg, to) = try navamsaLeg()
        for t in [0, 0.15, 0.3, 0.45, 0.6, 0.84] {
            try KundliSnapshotTests.shoot("travel-\(Int(t * 100)).png", width: 340, frame(leg, to, at: t).padding(10))
        }
        try KundliSnapshotTests.shoot("travel-settled.png", width: 340, frame(leg, to, at: 10).padding(10))
        try KundliSnapshotTests.shoot("travel-still.png", width: 340,
            KundliChartView(chart: to.chart, selected: .constant(nil), marks: to.marks).padding(10))
        let birth = try XCTUnwrap(MainChart.reading(.birth, chart: try fixture().chart, set: try fixture()))
        try KundliSnapshotTests.shoot("travel-birth-still.png", width: 340,
            KundliChartView(chart: birth.chart, selected: .constant(nil), marks: birth.marks).padding(10))
        let fade = try navamsaLeg(fades: true)
        try KundliSnapshotTests.shoot("travel-reduce-motion-15.png", width: 340, frame(fade.leg, fade.to, at: 0.15).padding(10))

        let set = try fixture()
        let rings = try XCTUnwrap(SudarshanRings(chart: set.chart))
        for drawn in [0.2, 0.45, 0.7, 1] {
            try KundliSnapshotTests.shoot("sudarshan-drawn-\(Int(drawn * 100)).png", width: 320,
                SudarshanView(rings: rings, selectedHouse: .constant(nil), script: .english, drawn: drawn).wheel)
        }
        let av = try XCTUnwrap(set.ashtakavarga)
        let ascendant = try XCTUnwrap(Rashi(english: av.ascendant))
        let marks = AshtakavargaTable.marks(av.sarva, ascendant: ascendant)
        for (counted, washed) in [(0.3, 0.0), (0.6, 0.0), (1.0, 0.0), (1.0, 0.5), (1.0, 1.0)] {
            try KundliSnapshotTests.shoot("ashtakavarga-\(Int(counted * 100))-\(Int(washed * 100)).png", width: 320,
                PointsChartView(ascendant: ascendant, points: av.sarva, counted: counted,
                                strongest: marks.strongest, weakest: marks.weakest, marksHigh: false, washed: washed)
                    .padding(10))
        }
    }
}
