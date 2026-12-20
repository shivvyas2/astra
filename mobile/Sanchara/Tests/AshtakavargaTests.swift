import SwiftUI
import XCTest
@testable import Sanchara

/// Ashtakavarga: the eight tables, where each is strongest and weakest, the
/// points chart the screen and the chat share, and the words under it.
final class AshtakavargaTests: XCTestCase {

    private func fixture(_ name: String = "chart-set") throws -> ChartSet {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("lib/charts/fixtures/\(name).json")
        return try JSONDecoder().decode(ChartSet.self, from: Data(contentsOf: url))
    }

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

    // MARK: - The tables

    func testTheTotalSumsTo337AndEachPlanetHasTwelveHouses() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        XCTAssertEqual(AshtakavargaTable.sarva.points(in: av).reduce(0, +), 337)
        XCTAssertEqual(AshtakavargaTable.all.count, 8)
        for table in AshtakavargaTable.all.dropFirst() {
            XCTAssertEqual(table.points(in: av).count, 12, "\(table)")
        }
        // The seven planets' tables add up to the total, house by house.
        let summed = (0..<12).map { sign in AshtakavargaTable.all.dropFirst().map { $0.points(in: av)[sign] }.reduce(0, +) }
        XCTAssertEqual(summed, av.sarva)
    }

    func testTheTablesComeInTheirClassicalOrder() {
        XCTAssertEqual(AshtakavargaTable.all, [
            .sarva, .planet("Sun"), .planet("Moon"), .planet("Mars"), .planet("Mercury"),
            .planet("Jupiter"), .planet("Venus"), .planet("Saturn"),
        ])
    }

    func testEachPlanetsMostIsUnderEight() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        for table in AshtakavargaTable.all.dropFirst() {
            XCTAssertLessThanOrEqual(table.points(in: av).max() ?? 9, 8, "\(table)")
        }
    }

    func testExtremesReturnEveryTiedSign() {
        let found = AshtakavargaTable.extremes([30, 30, 22, 25, 28, 22, 26, 27, 29, 24, 23, 28])
        XCTAssertEqual(found.strongest, [0, 1])
        XCTAssertEqual(found.weakest, [2, 5])
    }

    func testExtremesOfNothingAreEmpty() {
        let found = AshtakavargaTable.extremes([])
        XCTAssertEqual(found.strongest, [])
        XCTAssertEqual(found.weakest, [])
    }

    // MARK: - The points chart

    func testTheCountShownIsThePointsTimesCounted() {
        XCTAssertEqual(PointsChartView.shown(39, counted: 1), 39)
        XCTAssertEqual(PointsChartView.shown(39, counted: 0), 0)
        XCTAssertEqual(PointsChartView.shown(39, counted: 0.5), 20)
        XCTAssertEqual(PointsChartView.shown(5, counted: 2), 5)
        XCTAssertEqual(PointsChartView.shown(5, counted: -1), 0)
    }

    func testAChatBlockBecomesPointsBySign() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        guard case .houses(let houses) = try chatPoints().content else { return XCTFail("Not houses") }
        let read = try XCTUnwrap(PointsChartView.bySign(houses))
        XCTAssertEqual(read.ascendant, .kumbha)
        XCTAssertEqual(read.points, av.sarva)
    }

    func testHousesAreCountedFromTheLagna() {
        XCTAssertEqual(AshtakavargaWords.house(sign: Rashi.kumbha.rawValue, ascendant: .kumbha), 1)
        XCTAssertEqual(AshtakavargaWords.house(sign: Rashi.dhanu.rawValue, ascendant: .kumbha), 11)
        XCTAssertEqual(AshtakavargaWords.house(sign: Rashi.mesha.rawValue, ascendant: .kumbha), 3)
    }

    // MARK: - Words

    func testTheTotalInWords() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        inLanguage("en") {
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.sarva.points(in: av), ascendant: .kumbha, script: .english), [
                "Strongest: 11th house (Sagittarius), 39 points.",
                "Weakest: 9th house (Libra), 20 points.",
            ])
            XCTAssertEqual(AshtakavargaWords.scale(.sarva), "Out of 337 across twelve houses; 28 is an average house.")
            XCTAssertEqual(AshtakavargaWords.scale(.planet("Sun")), "Out of 8 in each house; 4 or more counts as support.")
        }
    }

    func testTiesNameEveryHouseWithItsSign() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        inLanguage("en") {
            // Venus: 6 in Mesha and Vrishabha, 3 in Mithuna, Karka and Simha.
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.planet("Venus").points(in: av), ascendant: .kumbha, script: .english), [
                "Strongest, tied: 3rd house (Aries) and 4th house (Taurus), 6 points.",
                "Weakest, tied: 5th house (Gemini), 6th house (Cancer), and 7th house (Leo), 3 points.",
            ])
            // Saturn: one point is "1 point".
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.planet("Saturn").points(in: av), ascendant: .kumbha, script: .english)[1],
                           "Weakest: 12th house (Capricorn), 1 point.")
            // Tied at one point each.
            XCTAssertEqual(AshtakavargaWords.sentences([1, 1, 2, 3, 4, 5, 6, 7, 2, 3, 4, 5], ascendant: .mesha, script: .english)[1],
                           "Weakest, tied: 1st house (Aries) and 2nd house (Taurus), 1 point.")
        }
    }

    func testHindiAndGujaratiUseHouseNumbersAndSignNames() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        let venus = AshtakavargaTable.planet("Venus").points(in: av)
        inLanguage("hi") {
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.sarva.points(in: av), ascendant: .kumbha, script: .hindi), [
                "सबसे मज़बूत: भाव 11 (धनु), 39 अंक।",
                "सबसे कमज़ोर: भाव 9 (तुला), 20 अंक।",
            ])
            XCTAssertEqual(AshtakavargaWords.sentences(venus, ascendant: .kumbha, script: .hindi), [
                "सबसे मज़बूत, बराबरी पर: भाव 3 (मेष) और भाव 4 (वृषभ), 6 अंक।",
                "सबसे कमज़ोर, बराबरी पर: भाव 5 (मिथुन), भाव 6 (कर्क) और भाव 7 (सिंह), 3 अंक।",
            ])
        }
        inLanguage("gu") {
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.sarva.points(in: av), ascendant: .kumbha, script: .gujarati), [
                "સૌથી મજબૂત: ભાવ 11 (ધન), 39 અંક.",
                "સૌથી નબળો: ભાવ 9 (તુલા), 20 અંક.",
            ])
            XCTAssertEqual(AshtakavargaWords.sentences(venus, ascendant: .kumbha, script: .gujarati), [
                "સૌથી મજબૂત, બરાબરીમાં: ભાવ 3 (મેષ) અને ભાવ 4 (વૃષભ), 6 અંક.",
                "સૌથી નબળા, બરાબરીમાં: ભાવ 5 (મિથુન), ભાવ 6 (કર્ક) અને ભાવ 7 (સિંહ), 3 અંક.",
            ])
        }
    }

    func testTheSignNameFollowsTheNameScript() {
        inLanguage("en") {
            XCTAssertEqual(AshtakavargaWords.sentences([5, 1, 2, 3, 4, 4, 4, 4, 4, 4, 4, 4], ascendant: .mesha, script: .sanskrit)[0],
                           "Strongest: 1st house (Mesha), 5 points.")
        }
    }

    func testOnlyTheChatTintsHighTotals() {
        XCTAssertTrue(PointsChartView.tintsHigh(31, marksHigh: true))
        XCTAssertFalse(PointsChartView.tintsHigh(29, marksHigh: true))
        XCTAssertFalse(PointsChartView.tintsHigh(39, marksHigh: false))
    }

    func testTheEyebrowFollowsTheChosenTable() {
        XCTAssertEqual(ChartScreen.eyebrow(ChartScreen.headerID(.sarva, table: .sarva)), "Sarvashtakavarga")
        XCTAssertEqual(ChartScreen.eyebrow(ChartScreen.headerID(.sarva, table: .planet("Saturn"))), "Bhinnashtakavarga")
        XCTAssertEqual(ChartScreen.headerID(.varga("D9"), table: .planet("Saturn")), .varga("D9"))
    }

    // MARK: - Payloads that cannot be read

    func testOnlyATableOfTwelveIsDrawn() {
        XCTAssertTrue(AshtakavargaTable.drawable(Array(repeating: 3, count: 12)))
        XCTAssertFalse(AshtakavargaTable.drawable([]))
        XCTAssertFalse(AshtakavargaTable.drawable([1, 2, 3, 4, 5]))
        XCTAssertFalse(AshtakavargaTable.drawable(Array(repeating: 3, count: 13)))
        XCTAssertEqual(AshtakavargaWords.sentences([1, 2, 3, 4, 5], ascendant: .mesha, script: .english), [])
    }

    func testAMissingPlanetHasNoTable() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        XCTAssertFalse(AshtakavargaTable.drawable(AshtakavargaTable.planet("Rahu").points(in: av)))
    }

    func testEqualHousesHaveNoRingsAndNoSentences() {
        let flat = Array(repeating: 4, count: 12)
        let rings = AshtakavargaTable.rings(flat, ascendant: .mesha)
        XCTAssertEqual(rings.strongest, [])
        XCTAssertEqual(rings.weakest, [])
        XCTAssertEqual(AshtakavargaWords.sentences(flat, ascendant: .mesha, script: .english), [])
    }

    func testRingsAreHousesFromTheLagna() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        let rings = AshtakavargaTable.rings(AshtakavargaTable.planet("Venus").points(in: av), ascendant: .kumbha)
        XCTAssertEqual(rings.strongest, [3, 4])
        XCTAssertEqual(rings.weakest, [5, 6, 7])
    }

    // MARK: - Rings inside their houses

    private let square = CGRect(x: 0, y: 0, width: 340, height: 340)

    private func distance(_ p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / (dx * dx + dy * dy)))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    private func edges(_ points: [CGPoint]) -> [(CGPoint, CGPoint)] {
        points.indices.map { (points[$0], points[($0 + 1) % points.count]) }
    }

    /// Inside a convex polygon: on the same side of every edge as its centre.
    private func inside(_ p: CGPoint, _ polygon: [CGPoint]) -> Bool {
        let c = CGPoint(x: polygon.map(\.x).reduce(0, +) / CGFloat(polygon.count),
                        y: polygon.map(\.y).reduce(0, +) / CGFloat(polygon.count))
        return edges(polygon).allSatisfy { a, b in
            let side = { (q: CGPoint) in (b.x - a.x) * (q.y - a.y) - (b.y - a.y) * (q.x - a.x) }
            return side(p) * side(c) > 0
        }
    }

    private func house(_ n: Int) -> [CGPoint] {
        KundliGeometry.polygon(house: n).map { CGPoint(x: $0.x * square.width, y: $0.y * square.height) }
    }

    func testEachRingLiesInsideItsHouseAtTheGap() {
        let gap = PointsChartView.ringGap
        for n in 1...12 {
            let ring = PointsChartView.inset(house: n, in: square, by: gap)
            XCTAssertEqual(ring.count, KundliGeometry.polygon(house: n).count, "house \(n)")
            for vertex in ring {
                XCTAssertTrue(inside(vertex, house(n)), "house \(n)")
                for (a, b) in edges(house(n)) {
                    XCTAssertGreaterThanOrEqual(distance(vertex, toSegment: a, b), gap - 0.01, "house \(n)")
                }
            }
        }
    }

    func testRingsOfNeighbouringHousesNeverTouch() {
        let gap = PointsChartView.ringGap
        for a in 1...12 {
            for b in 1...12 where b > a {
                let shared = Set(house(a).map { "\(Int($0.x.rounded())),\(Int($0.y.rounded()))" })
                    .intersection(house(b).map { "\(Int($0.x.rounded())),\(Int($0.y.rounded()))" })
                guard shared.count >= 2 else { continue }   // they share an edge
                let ra = PointsChartView.inset(house: a, in: square, by: gap)
                let rb = PointsChartView.inset(house: b, in: square, by: gap)
                let apart = min(
                    ra.flatMap { p in edges(rb).map { distance(p, toSegment: $0.0, $0.1) } }.min() ?? 0,
                    rb.flatMap { p in edges(ra).map { distance(p, toSegment: $0.0, $0.1) } }.min() ?? 0
                )
                XCTAssertGreaterThanOrEqual(apart, 2 * gap - 0.01, "houses \(a) and \(b)")
            }
        }
    }

    func testChipsNameThePlanetInTheChosenScript() {
        inLanguage("en") {
            XCTAssertEqual(AshtakavargaTable.sarva.label(script: .english), "Total")
            XCTAssertEqual(AshtakavargaTable.planet("Saturn").label(script: .english), "Saturn")
            XCTAssertEqual(AshtakavargaTable.planet("Saturn").label(script: .sanskrit),
                           ChartPlanet.name(english: "Saturn", in: .sanskrit))
        }
    }

    func testEachTableOpensItsCatalogueEntry() {
        XCTAssertEqual(AshtakavargaTable.sarva.id, .sarva)
        XCTAssertEqual(AshtakavargaTable.planet("Mars").id, .bhinna("Mars"))
        XCTAssertEqual(AshtakavargaTable(.bhinna("Mars")), .planet("Mars"))
        XCTAssertEqual(AshtakavargaTable(.sarva), .sarva)
    }

    // MARK: - Pictures to look at

    /// The chat's points block for the fixture's total, as a reply carries it:
    /// twelve houses from the Lagna, Kumbha first.
    private func chatPoints() throws -> ChartBlock {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        let start = try XCTUnwrap(Rashi(english: av.ascendant)).rawValue
        let rows = (0..<12).map { house -> String in
            let sign = (start + house) % 12
            return "- \(house + 1) \(Rashi.englishNames[sign]): \(av.sarva[sign])"
        }
        let text = (["**Chart SAV (Asha)**"] + rows).joined(separator: "\n") + "\n\nWords."
        return try XCTUnwrap(ChartBlock.split(text).charts.first)
    }

    /// Writes PNGs into `CHART_SHOTS_DIR`; does nothing without it. The
    /// screen is drawn without its scroll view and navigation bar, which
    /// `ImageRenderer` cannot draw; a planet's table is drawn as it looks
    /// once its chip is tapped.
    @MainActor
    func testWritesPicturesWhenAsked() async throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        try KundliSnapshotTests.shoot("chat-points.png", width: 360, ChartBlockView(block: try chatPoints()).padding(16))

        let set = try fixture()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { set })
        await store.load(for: set.chart)
        func page(_ table: AshtakavargaTable) -> some View {
            ChartScreen(id: .sarva, chart: set.chart, store: store, script: .followingLanguage,
                        table: table, chipsScroll: false).page
                .fixedSize(horizontal: false, vertical: true)
        }
        try inLanguage("en") {
            try KundliSnapshotTests.shoot("ashtakavarga-total.png", width: 390, page(.sarva))
            try KundliSnapshotTests.shoot("ashtakavarga-saturn.png", width: 390, page(.planet("Saturn")))
            // Venus in the fixture ties at both ends: 6 in houses 3 and 4, 3 in houses 5, 6 and 7.
            try KundliSnapshotTests.shoot("ashtakavarga-ties.png", width: 390, page(.planet("Venus")))
        }
        try inLanguage("hi") {
            try KundliSnapshotTests.shoot("ashtakavarga-total-hi.png", width: 390, page(.sarva))
        }
        try inLanguage("gu") {
            try KundliSnapshotTests.shoot("ashtakavarga-ties-gu.png", width: 390, page(.planet("Venus")))
        }
    }
}
