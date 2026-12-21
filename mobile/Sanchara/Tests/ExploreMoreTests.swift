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
            XCTAssertEqual(ChartQuestion.text(for: .bhinna("Mars")), "What do my Ashtakavarga points for Mars show?")
            XCTAssertEqual(ChartQuestion.text(for: .bhinna("Saturn")), "What do my Ashtakavarga points for Saturn show?")
            XCTAssertEqual(ChartQuestion.text(for: .dasha), "What is my dasha timeline telling me?")
        }
    }

    func testTheAshtakavargaQuestionFollowsTheChosenChip() {
        inLanguage("en") {
            let total = ChartScreen.headerID(.sarva, table: .sarva)
            XCTAssertEqual(ChartQuestion.text(for: total), "What does my Ashtakavarga show?")
            let venus = ChartScreen.headerID(.sarva, table: .planet("Venus"))
            XCTAssertEqual(ChartQuestion.text(for: venus), "What do my Ashtakavarga points for Venus show?")
        }
        inLanguage("hi") {
            let name = ChartPlanet.name(english: "Venus", in: .hindi)
            let text = ChartQuestion.text(for: .bhinna("Venus")) ?? ""
            XCTAssertTrue(text.contains(name), text)
            XCTAssertFalse(text.contains("Venus"), text)
        }
        inLanguage("gu") {
            let name = ChartPlanet.name(english: "Venus", in: .gujarati)
            let text = ChartQuestion.text(for: .bhinna("Venus")) ?? ""
            XCTAssertTrue(text.contains(name), text)
            XCTAssertFalse(text.contains("Venus"), text)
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
        // Plain numbers before से and માંથી: a formatted ordinal is the wrong case there.
        inLanguage("hi") {
            XCTAssertEqual(ChalitWords.sentence(planet: "मंगल", from: 4, to: 5), "मंगल भाव 4 से भाव 5 में जाता है।")
        }
        inLanguage("gu") {
            XCTAssertEqual(ChalitWords.sentence(planet: "મંગળ", from: 4, to: 5), "મંગળ ભાવ 4 માંથી ભાવ 5 માં જાય છે.")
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

    func testANameThatIsItsOwnClassicalNameIsShownOnce() {
        inLanguage("hi") {
            XCTAssertNil(ExploreMoreSection.subtitle(.chart(.chalit)))
            XCTAssertNil(ChartScreen.eyebrow(.chalit))
            XCTAssertEqual(ExploreMoreSection.subtitle(.chart(.sun)), "Surya lagna")
            XCTAssertEqual(ChartScreen.eyebrow(.varga("D7")), "D7")
        }
    }

    // MARK: - What the chart screen shows

    func testTheChartScreenSaysWhyAChartIsMissing() {
        typealias C = ChartScreen.Content
        let content = ChartScreen.content
        XCTAssertEqual(content(.varga("D7"), true, true, .ready), C.chart)
        XCTAssertEqual(content(.varga("D7"), false, true, .ready), C.needsBirthTime)
        XCTAssertEqual(content(.chalit, false, false, .offline), C.needsBirthTime)
        // No set: nothing tried yet, or a fetch running, is loading; only a failed fetch asks for a connection.
        XCTAssertEqual(content(.varga("D7"), true, false, .idle), C.loading)
        XCTAssertEqual(content(.varga("D7"), true, false, .loading), C.loading)
        XCTAssertEqual(content(.chalit, true, false, .offline), C.needsConnection)
        // The Sun chart needs neither.
        XCTAssertEqual(content(.sun, false, false, .offline), C.chart)
        let before = ChartCatalogue.withheld
        defer { ChartCatalogue.withheld = before }
        ChartCatalogue.withheld = [.chalit]
        XCTAssertEqual(content(.chalit, true, true, .ready), C.withheld)
    }

    /// A view starts a load only when nothing has been tried: never while
    /// one runs, never after a failure (that would loop), never when the
    /// chart needs no set or there is no birth time.
    func testAViewStartsALoadOnlyWhenNothingHasBeenTried() {
        for state in [ChartSetStore.State.idle, .loading, .ready, .offline] {
            XCTAssertEqual(ChartLoad.shouldStart(needsSet: true, timeKnown: true, state: state), state == .idle, "\(state)")
            XCTAssertFalse(ChartLoad.shouldStart(needsSet: false, timeKnown: true, state: state), "\(state)")
            XCTAssertFalse(ChartLoad.shouldStart(needsSet: true, timeKnown: false, state: state), "\(state)")
        }
    }

    func testWhichChartsNeedTheSet() {
        XCTAssertTrue(ChartCatalogue.needsSet(.varga("D7")))
        XCTAssertTrue(ChartCatalogue.needsSet(.chalit))
        XCTAssertFalse(ChartCatalogue.needsSet(.sun))
        XCTAssertFalse(ChartCatalogue.needsSet(.transit))
    }

    /// A row and the screen it opens read the same store state the same way.
    func testARowAndItsScreenNeverDisagree() {
        let pairs: [(ChartCatalogue.ExploreRow, ChartID)] = [(.divisional, .varga("D2")), (.chart(.chalit), .chalit), (.chart(.sun), .sun)]
        for (row, id) in pairs {
            for state in [ChartSetStore.State.idle, .loading, .ready, .offline] {
                for timeKnown in [true, false] {
                    let rowSays = ExploreMoreSection.status(row, timeKnown: timeKnown, hasSet: false, state: state)
                    let screenSays = ChartScreen.content(id, timeKnown: timeKnown, hasSet: false, state: state)
                    let expected: ChartScreen.Content = switch rowSays {
                    case .open: .chart
                    case .needsBirthTime: .needsBirthTime
                    case .loading: .loading
                    case .needsConnection: .needsConnection
                    }
                    XCTAssertEqual(screenSays, expected, "\(row) \(state) \(timeKnown)")
                }
            }
        }
    }

    /// The key's "birth time is not known" note belongs to a chart counted
    /// from the Moon for that reason, never to the Sun chart.
    func testTheKeyNamesTheMoonOnlyOnTheMoonChart() throws {
        let unknown = try fixture("chart-set-time-unknown")
        let known = try fixture()
        let sun = try XCTUnwrap(MainChart.reading(.sun, chart: unknown.chart, set: unknown))
        XCTAssertFalse(ChartPanel.keyCountsFromMoon(sun, timeKnown: false))
        let moon = try XCTUnwrap(MainChart.reading(.moon, chart: unknown.chart, set: unknown))
        XCTAssertTrue(ChartPanel.keyCountsFromMoon(moon, timeKnown: false))
        let moonKnown = try XCTUnwrap(MainChart.reading(.moon, chart: known.chart, set: known))
        XCTAssertFalse(ChartPanel.keyCountsFromMoon(moonKnown, timeKnown: true))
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
            try KundliSnapshotTests.shoot("explore-offline-ax5.png", width: 390,
                section(set.chart, offline).environment(\.dynamicTypeSize, .accessibility5)
                    .fixedSize(horizontal: false, vertical: true))
            try KundliSnapshotTests.shoot("divisional-list.png", width: 390,
                DivisionalListScreen(chart: set.chart, store: loaded, script: .english).page)
            for (name, id) in [("chart-d7.png", ChartID.varga("D7")), ("chart-chalit.png", .chalit), ("chart-sun.png", .sun)] {
                try KundliSnapshotTests.shoot(name, width: 390,
                    ChartScreen(id: id, chart: set.chart, store: loaded, script: .english).page
                        .fixedSize(horizontal: false, vertical: true))
            }
            // No birth time: the Sun chart with its key open, and D7 saying why it is missing.
            try KundliSnapshotTests.shoot("chart-sun-time-unknown.png", width: 390,
                ChartScreen(id: .sun, chart: unknown.chart, store: unknownStore, script: .english, keyStartsOpen: true).page
                    .fixedSize(horizontal: false, vertical: true))
            try KundliSnapshotTests.shoot("chart-d7-needs-time.png", width: 390,
                ChartScreen(id: .varga("D7"), chart: unknown.chart, store: unknownStore, script: .english).page
                    .fixedSize(horizontal: false, vertical: true))
        }
    }
}
