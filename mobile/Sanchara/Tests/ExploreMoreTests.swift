import SwiftUI
import XCTest
@testable import Sanchara

@MainActor
final class ExploreMoreTests: XCTestCase {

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

    // MARK: - Ask about this chart

    func testAVargaQuestionNamesTheChart() {
        inLanguage("en") {
            XCTAssertEqual(ChartQuestion.text(for: .varga("D7")), "What does my D7 Saptamsa chart show?")
            XCTAssertEqual(ChartQuestion.text(for: .birth), "What stands out in my birth chart?")
            XCTAssertEqual(ChartQuestion.text(for: .moon), "What does my chart from the Moon show?")
            XCTAssertEqual(ChartQuestion.text(for: .sarva), "What does my Ashtakavarga show?")
            XCTAssertEqual(ChartQuestion.text(for: .bhinna("Mars")), "What does my Ashtakavarga show?")
            XCTAssertEqual(ChartQuestion.text(for: .dasha), "What is my dasha timeline telling me?")
        }
    }

    func testAVargaQuestionKeepsItsNumberInEveryLanguage() {
        inLanguage("hi") {
            let text = ChartQuestion.text(for: .varga("D7")) ?? ""
            XCTAssertTrue(text.contains("D7"), text)
            XCTAssertFalse(text.contains("What does my"), text)
        }
    }

    /// The chat has no computed facts behind these, so they get no question.
    func testChartsTheChatCannotLookUpHaveNoQuestion() {
        for id in [ChartID.chalit, .sun, .sudarshan, .transit] {
            XCTAssertNil(ChartQuestion.text(for: id), "\(id)")
        }
    }

    /// Every chart with a question offers the button, and only those.
    func testTheQuestionsFollowTheCatalogue() {
        let all: [ChartID] = [.birth, .moon, .sun, .sarva, .bhinna("Sun"), .sudarshan, .chalit, .transit, .dasha]
            + ChartCatalogue.divisional.map(ChartID.varga)
        for id in all {
            XCTAssertEqual(ChartQuestion.text(for: id) != nil, ChartCatalogue.entry(id).canAsk, "\(id)")
        }
    }

    // MARK: - Bhava Chalit in words

    func testAMovedPlanetIsSaidInWords() {
        inLanguage("en") {
            XCTAssertEqual(ChalitWords.sentence(planet: "Mars", from: 4, to: 5), "Mars moves from the 4th to the 5th.")
            XCTAssertEqual(ChalitWords.sentence(planet: "Moon", from: 1, to: 12), "Moon moves from the 1st to the 12th.")
        }
    }

    func testChalitSentencesAreOnePerMovedPlanet() throws {
        let set = try fixture()
        let chalit = try XCTUnwrap(set.chalit)
        inLanguage("en") {
            let lines = ChalitWords.sentences(chalit, script: .english)
            XCTAssertEqual(lines.count, chalit.planets.filter(\.moved).count)
            XCTAssertTrue(lines.contains("Moon moves from the 1st to the 12th."), "\(lines)")
        }
        let still = Chalit(houses: chalit.houses, planets: chalit.planets.map {
            ChalitPlanet(name: $0.name, house: $0.rashiHouse, rashiHouse: $0.rashiHouse, moved: false)
        })
        XCTAssertEqual(ChalitWords.sentences(still, script: .english), [])
    }

    // MARK: - The rows

    func testTheSectionListsSevenRowsInCatalogueOrder() {
        XCTAssertEqual(ExploreMoreSection.rows(), ChartCatalogue.explore)
        XCTAssertEqual(ExploreMoreSection.rows().count, 7)
    }

    func testAWithheldChartIsNotListed() {
        let before = ChartCatalogue.withheld
        defer { ChartCatalogue.withheld = before }
        ChartCatalogue.withheld = [.chalit]
        let rows = ExploreMoreSection.rows()
        XCTAssertFalse(rows.contains(.chart(.chalit)))
        XCTAssertEqual(rows.count, 6)
    }

    func testAWithheldVargaLeavesTheListAndTheSteps() {
        let before = ChartCatalogue.withheld
        defer { ChartCatalogue.withheld = before }
        ChartCatalogue.withheld = [.varga("D7")]
        XCTAssertFalse(DivisionalListScreen.codes().contains("D7"))
        XCTAssertEqual(ChartScreen.steps(from: "D4").next, "D10")
        ChartCatalogue.withheld = Set(ChartCatalogue.divisional.map(ChartID.varga))
        XCTAssertFalse(ExploreMoreSection.rows().contains(.divisional))
    }

    func testWhatEachRowSays() {
        typealias S = ExploreMoreSection.RowStatus
        let status = ExploreMoreSection.status
        // Everything open with a birth time and a set.
        for row in ChartCatalogue.explore {
            XCTAssertEqual(status(row, true, true, .ready), S.open, "\(row)")
        }
        // No birth time: the charts that need it say so; the rest stay open.
        XCTAssertEqual(status(.divisional, false, true, .ready), .needsBirthTime)
        XCTAssertEqual(status(.chart(.chalit), false, true, .ready), .needsBirthTime)
        XCTAssertEqual(status(.chart(.sun), false, false, .offline), .open)
        XCTAssertEqual(status(.chart(.transit), false, false, .offline), .open)
        XCTAssertEqual(status(.chart(.dasha), false, false, .offline), .open)
        // No set yet: loading is quiet; only offline asks for a connection.
        XCTAssertEqual(status(.divisional, true, false, .loading), .loading)
        XCTAssertEqual(status(.divisional, true, false, .idle), .loading)
        XCTAssertEqual(status(.chart(.sarva), true, false, .offline), .needsConnection)
        XCTAssertEqual(status(.chart(.chalit), true, false, .offline), .needsConnection)
    }

    // MARK: - Stepping through the fourteen

    func testTheStepsStopAtTheEnds() {
        XCTAssertEqual(DivisionalListScreen.codes(), ChartCatalogue.divisional)
        XCTAssertNil(ChartScreen.steps(from: "D2").previous)
        XCTAssertEqual(ChartScreen.steps(from: "D2").next, "D3")
        XCTAssertEqual(ChartScreen.steps(from: "D7").previous, "D4")
        XCTAssertEqual(ChartScreen.steps(from: "D7").next, "D10")
        XCTAssertEqual(ChartScreen.steps(from: "D60").previous, "D45")
        XCTAssertNil(ChartScreen.steps(from: "D60").next)
    }

    // MARK: - What the chart screen draws

    func testTheSunChartNeedsNoSet() throws {
        let set = try fixture()
        let sun = try XCTUnwrap(MainChart.reading(.sun, chart: set.chart, set: nil))
        XCTAssertEqual(sun.chart, set.chart.suryaLagna())
        XCTAssertEqual(sun.marks, ChartMarks.birth(set.chart))
        XCTAssertFalse(sun.fromMoon)
    }

    func testChalitIsDrawnFromTheSet() throws {
        let set = try fixture()
        XCTAssertNil(MainChart.reading(.chalit, chart: set.chart, set: nil))
        let chalit = try XCTUnwrap(MainChart.reading(.chalit, chart: set.chart, set: set))
        XCTAssertEqual(chalit.chart, try XCTUnwrap(set.chalit).natal(from: set.chart))
        XCTAssertEqual(chalit.marks, ChartMarks.chalit(try XCTUnwrap(set.chalit)))
    }

    func testAnyVargaIsDrawnFromTheSet() throws {
        let set = try fixture()
        let d7 = try XCTUnwrap(MainChart.reading(.varga("D7"), chart: set.chart, set: set))
        XCTAssertEqual(d7.chart, try XCTUnwrap(set.varga("D7")).natal(from: set.chart))
        XCTAssertEqual(d7.varga, set.varga("D7"))
        inLanguage("en") { XCTAssertEqual(d7.chartName, "Saptamsa") }
    }

    // MARK: - Pictures to look at

    private struct Offline: Error {}

    private func store(_ set: ChartSet?, for chart: NatalChart) async -> ChartSetStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: {
            guard let set else { throw Offline() }
            return set
        })
        await store.load(for: chart)
        return store
    }

    /// Writes the section and the screens as PNGs into `CHART_SHOTS_DIR`;
    /// does nothing without it. The pushed screens are drawn without their
    /// scroll view and navigation bar, which `ImageRenderer` cannot draw.
    func testWritesPicturesWhenAsked() async throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        let set = try fixture()
        let unknown = try fixture("chart-set-time-unknown")
        let loaded = await store(set, for: set.chart)
        let offline = await store(nil, for: set.chart)
        XCTAssertEqual(offline.state, .offline)
        let unknownStore = await store(unknown, for: unknown.chart)

        func section(_ chart: NatalChart, _ store: ChartSetStore) -> some View {
            ExploreMoreSection(chart: chart, store: store, script: .english, onAddBirthTime: {}).padding(20)
        }
        try inLanguage("en") {
            try KundliSnapshotTests.shoot("explore.png", width: 390, section(set.chart, loaded))
            try KundliSnapshotTests.shoot("explore-time-unknown.png", width: 390, section(unknown.chart, unknownStore))
            try KundliSnapshotTests.shoot("explore-offline.png", width: 390, section(set.chart, offline))
            try KundliSnapshotTests.shoot("divisional-list.png", width: 390,
                DivisionalListScreen(chart: set.chart, store: loaded, script: .english).page)
            for (name, id) in [("chart-d7.png", ChartID.varga("D7")), ("chart-chalit.png", .chalit), ("chart-sun.png", .sun)] {
                try KundliSnapshotTests.shoot(name, width: 390,
                    ChartScreen(id: id, chart: set.chart, store: loaded, script: .english).page
                        .fixedSize(horizontal: false, vertical: true))
            }
        }
    }
}
