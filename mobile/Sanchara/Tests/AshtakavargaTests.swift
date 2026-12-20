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
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.sarva.points(in: av), ascendant: .kumbha), [
                "Strongest: 11th house, 39 points.",
                "Weakest: 9th house, 20 points.",
            ])
            XCTAssertEqual(AshtakavargaWords.scale(.sarva), "Out of 337 across twelve houses; 28 is an average house.")
            XCTAssertEqual(AshtakavargaWords.scale(.planet("Sun")), "Out of 8 in each house; 4 is average.")
        }
    }

    func testTiesNameEveryHouseInOrder() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        inLanguage("en") {
            // Venus: 6 in Mesha and Vrishabha, 3 in Mithuna, Karka and Simha.
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.planet("Venus").points(in: av), ascendant: .kumbha), [
                "Strongest: 3rd and 4th house, 6 points.",
                "Weakest: 5th, 6th, and 7th house, 3 points.",
            ])
            // Saturn: one point is "1 point".
            XCTAssertEqual(AshtakavargaWords.sentences(AshtakavargaTable.planet("Saturn").points(in: av), ascendant: .kumbha)[1],
                           "Weakest: 12th house, 1 point.")
        }
    }

    func testHindiAndGujaratiUseHouseNumbers() throws {
        let av = try XCTUnwrap(try fixture().ashtakavarga)
        let venus = AshtakavargaTable.planet("Venus").points(in: av)
        inLanguage("hi") {
            XCTAssertEqual(AshtakavargaWords.sentences(venus, ascendant: .kumbha), [
                "सबसे मज़बूत: भाव 3 और 4, 6 अंक।",
                "सबसे कमज़ोर: भाव 5, 6 और 7, 3 अंक।",
            ])
        }
        inLanguage("gu") {
            XCTAssertEqual(AshtakavargaWords.sentences(venus, ascendant: .kumbha)[0], "સૌથી મજબૂત: ભાવ 3 અને 4, 6 અંક.")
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
        let av = try XCTUnwrap(set.ashtakavarga)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { set })
        await store.load(for: set.chart)
        func page() -> some View {
            ChartScreen(id: .sarva, chart: set.chart, store: store, script: .followingLanguage).page
                .fixedSize(horizontal: false, vertical: true)
        }
        func table(_ table: AshtakavargaTable) -> some View {
            AshtakavargaScreen(chart: set.chart, av: av, script: .english, table: table).padding(20)
        }
        try inLanguage("en") {
            try KundliSnapshotTests.shoot("ashtakavarga-total.png", width: 390, page())
            try KundliSnapshotTests.shoot("ashtakavarga-saturn.png", width: 390, table(.planet("Saturn")))
            // Venus in the fixture ties at both ends: 6 in houses 3 and 4, 3 in houses 5, 6 and 7.
            try KundliSnapshotTests.shoot("ashtakavarga-ties.png", width: 390, table(.planet("Venus")))
            // The chip row unscrolled, as it reads once scrolled across.
            try KundliSnapshotTests.shoot("ashtakavarga-chips.png", width: 640,
                AshtakavargaScreen(chart: set.chart, av: av, script: .english, table: .planet("Saturn")).chipRow.padding(20))
        }
        try inLanguage("hi") {
            try KundliSnapshotTests.shoot("ashtakavarga-total-hi.png", width: 390, page())
        }
    }
}
