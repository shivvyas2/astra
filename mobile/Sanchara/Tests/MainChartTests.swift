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

    func testTheSetCanSayTheTimeIsUnknown() throws {
        let set = try fixture()
        let unknown = try fixture("chart-set-time-unknown")
        XCTAssertEqual(MainChart.options(chart: set.chart, set: set), [.birth, .moon, .varga("D9")])
        XCTAssertEqual(MainChart.options(chart: set.chart, set: nil), [.birth, .moon, .varga("D9")])
        XCTAssertEqual(MainChart.options(chart: set.chart, set: unknown), [.moon])
    }

    func testTheTableFollowsTheSwitch() throws {
        let set = try fixture()
        let navamsa = try XCTUnwrap(MainChart.shown(.varga("D9"), chart: set.chart, set: set))
        XCTAssertEqual(navamsa.id, .varga("D9"))
        XCTAssertEqual(navamsa.chart, set.varga("D9")?.natal(from: set.chart))
        XCTAssertEqual(navamsa.varga, set.varga("D9"))
        XCTAssertEqual(navamsa.marks, ChartMarks.varga(try XCTUnwrap(set.varga("D9"))))

        let unknown = try fixture("chart-set-time-unknown")
        let moon = try XCTUnwrap(MainChart.shown(.birth, chart: unknown.chart, set: unknown))
        XCTAssertEqual(moon.id, .moon)
        XCTAssertEqual(moon.chart, unknown.chart.chandraLagna())
    }

    /// Navamsa loading or out of reach: nothing is described, rather than the
    /// birth chart under Navamsa's name.
    func testNothingIsShownWhileTheChartIsMissing() throws {
        let set = try fixture()
        XCTAssertNil(MainChart.shown(.varga("D9"), chart: set.chart, set: nil))
    }

    // MARK: - What the house sheet is told

    func testTheHouseSheetKnowsWhichChartItIsIn() throws {
        let set = try fixture()
        let birth = try XCTUnwrap(MainChart.shown(.birth, chart: set.chart, set: set))
        XCTAssertFalse(birth.fromMoon)
        XCTAssertNil(birth.chartName)

        // A known birth time, and the Moon chart picked on the switch.
        XCTAssertTrue(set.chart.isTimeKnown)
        let moon = try XCTUnwrap(MainChart.shown(.moon, chart: set.chart, set: set))
        XCTAssertTrue(moon.fromMoon)
        XCTAssertNil(moon.chartName)

        inLanguage("en") {
            let navamsa = MainChart.shown(.varga("D9"), chart: set.chart, set: set)
            XCTAssertEqual(navamsa?.fromMoon, false)
            XCTAssertEqual(navamsa?.chartName, "Navamsa")
        }
    }

    func testADivisionalPlanetIsDescribedFromItsBirthPosition() throws {
        let set = try fixture()
        let navamsa = try XCTUnwrap(MainChart.shown(.varga("D9"), chart: set.chart, set: set))
        let sun = try XCTUnwrap(navamsa.chart.planet(named: "Sun"))
        inLanguage("en") {
            XCTAssertEqual(navamsa.detail(sun, script: .english), "From Aquarius 29°11', part 9 of 9")
            XCTAssertFalse(navamsa.spoken(sun, script: .english).contains("29°11', house"),
                           "never the birth degree as if it were a Navamsa position")
            XCTAssertTrue(navamsa.spoken(sun, script: .english).contains("Gemini"))
        }
        let birth = try XCTUnwrap(MainChart.shown(.birth, chart: set.chart, set: set))
        XCTAssertEqual(birth.detail(try XCTUnwrap(set.chart.planet(named: "Sun")), script: .english), "Purva Bhadrapada")
    }

    /// The R beside the name says retrograde; the words do not repeat it, and
    /// VoiceOver says it once.
    func testRetrogradeIsSaidOnce() throws {
        let set = try fixture()
        let birth = try XCTUnwrap(MainChart.shown(.birth, chart: set.chart, set: set))
        let jupiter = try XCTUnwrap(set.chart.planet(named: "Jupiter"))
        inLanguage("en") {
            XCTAssertEqual(birth.words("Jupiter"), ["exalted"])
            let spoken = birth.spoken(jupiter, script: .english)
            XCTAssertEqual(spoken.components(separatedBy: "retrograde").count - 1, 1, spoken)
            XCTAssertTrue(spoken.contains("exalted"), spoken)
        }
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
            ["exalted", "own sign", "too close to the Sun", "same sign as the birth chart"]
        )
        XCTAssertEqual(ChartPlanetTable.words([.debilitated]), ["debilitated"])
        XCTAssertEqual(ChartPlanetTable.words([.retrograde]), [], "the R beside the name says it")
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

        // The birth table at the largest text size.
        let birth = try XCTUnwrap(MainChart.shown(.birth, chart: set.chart, set: set))
        try KundliSnapshotTests.shoot("birth-ax3.png", width: 390,
            ChartPlanetTable(reading: birth, script: .english, onSelect: { _ in })
                .padding(20)
                .environment(\.dynamicTypeSize, .accessibility5))

        // A Navamsa house holding two planets, one of them vargottama: the
        // invented set with Mercury moved into Venus's house.
        let crowded = try withMercuryBesideVenus(set)
        let navamsa = try XCTUnwrap(MainChart.shown(.varga("D9"), chart: crowded.chart, set: crowded))
        let house = try XCTUnwrap(navamsa.chart.house(1))
        XCTAssertEqual(house.planets.map(\.name).sorted(), ["Mercury", "Venus"])
        try KundliSnapshotTests.shoot("house-sheet-navamsa.png", width: 390,
            HouseDetailSheet(house: house, onAsk: { _ in }, reading: navamsa).details)
    }

    private func withMercuryBesideVenus(_ set: ChartSet) throws -> ChartSet {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(set)) as? [String: Any])
        var vargas = try XCTUnwrap(json["vargas"] as? [[String: Any]])
        let index = try XCTUnwrap(vargas.firstIndex { $0["varga"] as? String == "D9" })
        var planets = try XCTUnwrap(vargas[index]["planets"] as? [[String: Any]])
        let mercury = try XCTUnwrap(planets.firstIndex { $0["name"] as? String == "Mercury" })
        planets[mercury]["sign"] = "Aries"
        planets[mercury]["house"] = 1
        planets[mercury]["dignity"] = "debilitated"
        vargas[index]["planets"] = planets
        json["vargas"] = vargas
        return try JSONDecoder().decode(ChartSet.self, from: JSONSerialization.data(withJSONObject: json))
    }
}

/// The section and the table as the screen stacks them.
private struct MainChartPreview: View {
    let chart: NatalChart
    let store: ChartSetStore
    let id: ChartID

    var body: some View {
        let shown = MainChart.shown(id, chart: chart, set: store.set(for: chart))
        VStack(alignment: .leading, spacing: 28) {
            MainChartSection(chart: chart, store: store, selection: .constant(id), selectedHouse: .constant(nil), script: .english)
            if let shown {
                ChartPlanetTable(reading: shown, script: .english, onSelect: { _ in })
            }
        }
        .padding(20)
    }
}
