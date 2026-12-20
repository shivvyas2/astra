import SwiftUI
import XCTest
@testable import Sanchara

@MainActor
final class MainChartTests: XCTestCase {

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

    // MARK: - Options

    func testThreeChartsWithABirthTimeAndOnlyTheMoonWithout() {
        XCTAssertEqual(MainChart.options(timeKnown: true), [.birth, .moon, .varga("D9")])
        XCTAssertEqual(MainChart.options(timeKnown: false), [.moon])
    }

    func testASelectionThatIsNotOfferedFallsBackToTheFirstOption() {
        XCTAssertEqual(MainChart.current(.varga("D9"), options: [.moon]), .moon)
        XCTAssertEqual(MainChart.current(.birth, options: [.moon]), .moon)
        XCTAssertEqual(MainChart.current(.moon, options: MainChart.options(timeKnown: true)), .moon)
    }

    // MARK: - What is drawn

    func testBirthIsTheChartItself() throws {
        let set = try fixture()
        XCTAssertEqual(MainChart.natal(for: .birth, chart: set.chart, set: nil), set.chart)
    }

    func testMoonIsTheChartCountedFromTheMoon() throws {
        let set = try fixture()
        XCTAssertEqual(MainChart.natal(for: .moon, chart: set.chart, set: nil), set.chart.chandraLagna())
    }

    func testNavamsaNeedsTheSet() throws {
        let set = try fixture()
        XCTAssertNil(MainChart.natal(for: .varga("D9"), chart: set.chart, set: nil))
        XCTAssertEqual(
            MainChart.natal(for: .varga("D9"), chart: set.chart, set: set),
            try XCTUnwrap(set.varga("D9")).natal(from: set.chart)
        )
    }

    func testTheTableFollowsTheSwitchAndFallsBackToTheBirthChart() throws {
        let set = try fixture()
        let navamsa = MainChart.shown(.varga("D9"), chart: set.chart, set: set)
        XCTAssertEqual(navamsa.id, .varga("D9"))
        XCTAssertEqual(navamsa.chart, set.varga("D9")?.natal(from: set.chart))
        XCTAssertEqual(navamsa.varga, set.varga("D9"))

        let waiting = MainChart.shown(.varga("D9"), chart: set.chart, set: nil)
        XCTAssertEqual(waiting.id, .birth)
        XCTAssertEqual(waiting.chart, set.chart)
        XCTAssertNil(waiting.varga)

        let unknown = try fixture("chart-set-time-unknown")
        let moon = MainChart.shown(.birth, chart: unknown.chart, set: unknown)
        XCTAssertEqual(moon.id, .moon)
        XCTAssertEqual(moon.chart, unknown.chart.chandraLagna())
    }

    // MARK: - Marks

    func testBirthMarksComeFromTheBirthChart() throws {
        let set = try fixture()
        XCTAssertEqual(MainChart.marks(for: .birth, chart: set.chart, set: nil), ChartMarks.birth(set.chart))
    }

    /// Dignity, retrograde and closeness to the Sun do not change when houses
    /// are counted from the Moon, and the turned chart carries no `derived`.
    func testMoonMarksAreTheBirthChartMarks() throws {
        let set = try fixture()
        let marks = MainChart.marks(for: .moon, chart: set.chart, set: nil)
        XCTAssertEqual(marks, ChartMarks.birth(set.chart))
        XCTAssertFalse(marks.isEmpty, "the fixture has an exalted Jupiter and Saturn in its own sign")
        XCTAssertEqual(ChartMarks.birth(set.chart.chandraLagna()).values.flatMap { $0 }.filter { $0 != .retrograde }, [],
                       "asking the turned chart would lose the dignities")
    }

    func testNavamsaMarksComeFromTheVarga() throws {
        let set = try fixture()
        XCTAssertEqual(MainChart.marks(for: .varga("D9"), chart: set.chart, set: nil), [:])
        XCTAssertEqual(
            MainChart.marks(for: .varga("D9"), chart: set.chart, set: set),
            ChartMarks.varga(try XCTUnwrap(set.varga("D9")))
        )
    }

    // MARK: - Marks in words

    func testMarksAreWrittenInTheTablesOrder() {
        XCTAssertEqual(
            ChartPlanetTable.words([.vargottama, .retrograde, .combust, .own, .exalted]),
            ["exalted", "own sign", "retrograde", "too close to the Sun", "same sign as the birth chart"]
        )
        XCTAssertEqual(ChartPlanetTable.words([.debilitated]), ["debilitated"])
        XCTAssertEqual(ChartPlanetTable.words([]), [])
    }

    func testMarksInWordsFollowTheAppLanguage() {
        inLanguage("hi") {
            XCTAssertNotEqual(ChartPlanetTable.words([.exalted]), ["exalted"])
        }
        inLanguage("gu") {
            XCTAssertNotEqual(ChartPlanetTable.words([.own]), ["own sign"])
        }
    }

    // MARK: - The house sheet's question

    /// The two questions the sheet asked before Navamsa existed, copied from
    /// the code as it was, in all three languages.
    func testBirthAndMoonQuestionsAreUnchanged() {
        let cases: [(String, String, String)] = [
            ("en",
             "What does my 7th house (Tula) say about partnership, marriage, others?",
             "Counting from my Moon, what does the 7th house (Tula) say about partnership, marriage, others?"),
            ("hi",
             "मेरा 7th भाव (Tula) partnership, marriage, others के बारे में क्या कहता है?",
             "मेरे चंद्र से गिनें तो 7th भाव (Tula) partnership, marriage, others के बारे में क्या कहता है?"),
            ("gu",
             "મારો 7th ભાવ (Tula) partnership, marriage, others વિશે શું કહે છે?",
             "મારા ચંદ્રથી ગણીએ તો 7th ભાવ (Tula) partnership, marriage, others વિશે શું કહે છે?"),
        ]
        for (code, birth, moon) in cases {
            inLanguage(code) {
                XCTAssertEqual(HouseDetailSheet.question(
                    ordinal: "7th", rashi: "Tula", domain: "Partnership, marriage, others",
                    chartName: nil, fromMoon: false), birth, code)
                XCTAssertEqual(HouseDetailSheet.question(
                    ordinal: "7th", rashi: "Tula", domain: "Partnership, marriage, others",
                    chartName: nil, fromMoon: true), moon, code)
            }
        }
    }

    func testTheNavamsaQuestionNamesTheChart() {
        inLanguage("en") {
            XCTAssertEqual(
                HouseDetailSheet.question(
                    ordinal: "7th", rashi: "Tula", domain: "Partnership, marriage, others",
                    chartName: "Navamsa", fromMoon: false),
                "What does my 7th house in Navamsa (Tula) say about partnership, marriage, others?"
            )
        }
        inLanguage("hi") {
            let text = HouseDetailSheet.question(
                ordinal: "7th", rashi: "Tula", domain: "Partnership, marriage, others",
                chartName: "नवांश", fromMoon: false)
            XCTAssertTrue(text.contains("नवांश") && text.contains("7th") && text.contains("Tula"), text)
        }
    }

    // MARK: - Pictures to look at

    private struct Offline: Error {}

    /// A store that has already fetched `set`, or failed to with nothing cached.
    private func store(_ set: ChartSet?, for chart: NatalChart) async -> ChartSetStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: {
            guard let set else { throw Offline() }
            return set
        })
        await store.load(for: chart)
        return store
    }

    /// Writes the new pieces as PNGs into `CHART_SHOTS_DIR`; does nothing without it.
    func testWritesPicturesWhenAsked() async throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        let set = try fixture()
        let unknown = try fixture("chart-set-time-unknown")
        let loaded = await store(set, for: set.chart)
        let offline = await store(nil, for: set.chart)
        XCTAssertEqual(offline.state, .offline)
        let unknownStore = await store(unknown, for: unknown.chart)
        // The charts at rest, not the first frame of their drawing.
        let drawn = [KundliReveal.key(for: set.chart), KundliReveal.key(for: unknown.chart.chandraLagna())]
        for key in drawn { MotionGate.recordPlayed(key, .onceEver) }
        defer { for key in drawn { UserDefaults.standard.removeObject(forKey: MotionGate.storageKey(key)) } }
        for (name, id) in [("birth.png", ChartID.birth), ("moon.png", .moon), ("navamsa.png", .varga("D9"))] {
            try KundliSnapshotTests.shoot(name, width: 390, MainChartPreview(chart: set.chart, store: loaded, id: id))
        }
        try KundliSnapshotTests.shoot("navamsa-offline.png", width: 390, MainChartPreview(chart: set.chart, store: offline, id: .varga("D9")))
        try KundliSnapshotTests.shoot("time-unknown.png", width: 390, MainChartPreview(chart: unknown.chart, store: unknownStore, id: .moon))
    }
}

/// The section and the table as the screen stacks them.
private struct MainChartPreview: View {
    let chart: NatalChart
    let store: ChartSetStore
    let id: ChartID

    var body: some View {
        let shown = MainChart.shown(id, chart: chart, set: store.set)
        VStack(alignment: .leading, spacing: 28) {
            MainChartSection(chart: chart, store: store, selection: .constant(id), selectedHouse: .constant(nil), script: .english)
            ChartPlanetTable(
                id: shown.id, shown: shown.chart, varga: shown.varga, birth: chart,
                script: .english, onSelect: { _ in }
            )
        }
        .padding(20)
    }
}
