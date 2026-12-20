import SwiftUI
import XCTest
@testable import Sanchara

/// The sky on any day, laid over the birth chart: which moment is asked for,
/// how its planets are counted, and what is kept when a fetch fails.
@MainActor
final class TransitModelTests: XCTestCase {

    private let kolkata = TimeZone(identifier: "Asia/Kolkata")!
    /// 20 December 2026, 15:45 in Kolkata.
    private let now = ISO8601DateFormatter().date(from: "2026-12-20T10:15:00Z")!

    private struct Offline: Error {}

    private func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    /// A day as the date picker gives it: some hour of that day in Kolkata.
    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = kolkata
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// An invented sky: every planet in Aries but the Moon, which is in `moon`
    /// and retrograde Saturn in Libra.
    nonisolated static func sky(moon: String = "Scorpio", sun: String = "Aries", at: String = "2026-12-20T10:15:00Z") -> TransitSky {
        TransitSky(at: at, planets: ChartPlanet.order.map { name in
            let sign = name == "Moon" ? moon : name == "Sun" ? sun : name == "Saturn" ? "Libra" : "Aries"
            return TransitPlanet(name: name, sign: sign, degree: 12.5, retrograde: name == "Saturn", nakshatra: nil)
        })
    }

    /// Counts the moments asked for, and answers each with `answer`.
    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [Date] = []
        var answer: @Sendable (Date) throws -> TransitSky = { _ in TransitModelTests.sky() }

        var moments: [Date] { lock.withLock { asked } }

        func fetch(_ moment: Date) throws -> TransitSky {
            lock.withLock { asked.append(moment) }
            return try answer(moment)
        }
    }

    private func model(_ chart: NatalChart = KundliSnapshotTests.shotChart, _ recorder: Recorder = Recorder()) -> TransitModel {
        TransitModel(chart: chart, timeZone: kolkata, fetch: { try recorder.fetch($0) }, now: { [now] in now })
    }

    private var timeUnknown: NatalChart {
        let chart = KundliSnapshotTests.shotChart
        return NatalChart(tradition: chart.tradition, ascendant: chart.ascendant, planets: chart.planets,
                          moonSign: chart.moonSign, sunSign: chart.sunSign, ayanamsa: chart.ayanamsa,
                          dasha: nil, derived: nil, timeKnown: false)
    }

    // MARK: - The moment

    func testAPickedDayIsNoonThereInItsZone() async {
        let model = model()
        await model.pick(day(2027, 3, 5))
        XCTAssertEqual(model.moment, date("2027-03-05T06:30:00Z"))
    }

    func testNoDayIsNow() {
        let model = model()
        XCTAssertNil(model.day)
        XCTAssertEqual(model.moment, now)
    }

    func testOneStepFromTodayIsTomorrowAtNoon() async {
        let model = model()
        await model.step(days: 1)
        XCTAssertEqual(model.moment, date("2026-12-21T06:30:00Z"))
        XCTAssertEqual(model.day, date("2026-12-21T06:30:00Z"))
    }

    func testSteppingBackToTodayIsNowAgain() async {
        let model = model()
        await model.step(days: 1)
        await model.step(days: -1)
        XCTAssertNil(model.day)
        XCTAssertEqual(model.moment, now)
    }

    func testPickingTodayIsNow() async {
        let model = model()
        await model.pick(day(2026, 12, 20, hour: 23))
        XCTAssertNil(model.day)
    }

    func testTodayComesBackFromAnyDay() async {
        let model = model()
        await model.pick(day(1999, 7, 1))
        await model.today()
        XCTAssertNil(model.day)
        XCTAssertEqual(model.moment, now)
    }

    // MARK: - The range

    /// Kolkata kept Madras time in 1900, 5:21:10 ahead of Greenwich, so its
    /// noon then was 06:38:50 UTC.
    func testTheRangeEndsStopTheSteps() async {
        let model = model()
        await model.pick(day(1900, 1, 1))
        XCTAssertFalse(model.canStep(days: -1))
        XCTAssertTrue(model.canStep(days: 1))
        await model.step(days: -1)
        XCTAssertEqual(model.moment, date("1900-01-01T06:38:50Z"))

        await model.pick(day(2100, 12, 31))
        XCTAssertFalse(model.canStep(days: 1))
        XCTAssertTrue(model.canStep(days: -1))
        await model.step(days: 1)
        XCTAssertEqual(model.moment, date("2100-12-31T06:30:00Z"))
    }

    func testADayOutsideTheRangeIsHeldToIt() async {
        let model = model()
        await model.pick(day(1850, 6, 1))
        XCTAssertEqual(model.moment, date("1900-01-01T06:38:50Z"))
        await model.pick(day(2200, 6, 1))
        XCTAssertEqual(model.moment, date("2100-12-31T06:30:00Z"))
    }

    // MARK: - Counting the sky

    /// Leo rises in the invented chart and its Moon is in Scorpio. A sky
    /// planet in Leo is in house 1 from the Lagna and house 10 from the Moon.
    func testASkyPlanetIsCountedFromTheChosenReference() async {
        let recorder = Recorder()
        recorder.answer = { _ in TransitModelTests.sky(sun: "Leo") }
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        XCTAssertEqual(model.reference, .lagna)
        XCTAssertEqual(model.overlay.first { $0.name == "Sun" }?.house, 1)
        XCTAssertEqual(model.base, KundliSnapshotTests.shotChart)

        model.reference = .moon
        XCTAssertEqual(model.overlay.first { $0.name == "Sun" }?.house, 10)
        XCTAssertEqual(model.base, KundliSnapshotTests.shotChart.chandraLagna())
    }

    func testWithoutABirthTimeTheSkyIsCountedFromTheMoon() async {
        let recorder = Recorder()
        recorder.answer = { _ in TransitModelTests.sky(sun: "Leo") }
        let model = model(timeUnknown, recorder)
        XCTAssertEqual(model.reference, .moon)
        XCTAssertFalse(model.offersReference)
        await model.today()
        model.reference = .lagna
        XCTAssertEqual(model.base, timeUnknown.chandraLagna())
        XCTAssertEqual(model.overlay.first { $0.name == "Sun" }?.house, 10)
    }

    func testTheOverlayKeepsTheSkysSignsAndRetrograde() async {
        let model = model()
        await model.today()
        let saturn = model.overlay.first { $0.name == "Saturn" }
        XCTAssertEqual(saturn?.sign, "Libra")
        XCTAssertEqual(saturn?.retrograde, true)
        XCTAssertEqual(model.overlay.count, 9)
    }

    /// The Moon moves a sign about every two and a quarter days; stepping
    /// through the days moves it a house when its sign changes.
    func testSteppingDaysMovesTheMoonAHouseWhenItsSignChanges() async {
        let recorder = Recorder()
        let start = now
        recorder.answer = { moment in
            let days = Int((moment.timeIntervalSince(start) / 86_400).rounded())
            let signs = ["Scorpio", "Scorpio", "Sagittarius", "Sagittarius", "Capricorn"]
            return TransitModelTests.sky(moon: signs[min(max(days, 0), signs.count - 1)])
        }
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        var houses = [model.overlay.first { $0.name == "Moon" }?.house]
        for _ in 0..<4 {
            await model.step(days: 1)
            houses.append(model.overlay.first { $0.name == "Moon" }?.house)
        }
        // Leo rising: Scorpio is the 4th, Sagittarius the 5th, Capricorn the 6th.
        XCTAssertEqual(houses, [4, 4, 5, 5, 6])
    }

    // MARK: - Fetching and keeping

    func testNothingTriedYetIsLoading() {
        XCTAssertEqual(model().state, .loading)
    }

    func testTwoLoadsInOneHourFetchOnce() async {
        let recorder = Recorder()
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        await model.today()
        await model.load()
        XCTAssertEqual(recorder.moments.count, 1)
        XCTAssertEqual(model.state, .ready)
    }

    func testSteppingBackDoesNotFetchAgain() async {
        let recorder = Recorder()
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        await model.step(days: 1)
        await model.step(days: -1)
        await model.step(days: 1)
        XCTAssertEqual(recorder.moments.count, 2)
    }

    func testAThrowingFetchIsOfflineAndKeepsTheLastSky() async {
        let recorder = Recorder()
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        let first = model.sky
        XCTAssertNotNil(first)
        recorder.answer = { _ in throw Offline() }
        await model.step(days: 1)
        XCTAssertEqual(model.state, .offline)
        XCTAssertEqual(model.sky, first)
        XCTAssertEqual(model.skyMoment, now)
    }

    func testAFirstFetchThatFailsIsOfflineWithNoSky() async {
        let recorder = Recorder()
        recorder.answer = { _ in throw Offline() }
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        XCTAssertEqual(model.state, .offline)
        XCTAssertNil(model.sky)
    }

    /// An older server has no transit route and answers 404.
    func testANotFoundIsOffline() async {
        let recorder = Recorder()
        recorder.answer = { _ in throw SancharaAPI.APIError.server("Not found") }
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        XCTAssertEqual(model.state, .offline)
        XCTAssertNil(model.sky)
    }

    func testTryingAgainAfterAFailureFetchesAgain() async {
        let recorder = Recorder()
        recorder.answer = { _ in throw Offline() }
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        recorder.answer = { _ in TransitModelTests.sky() }
        await model.load()
        XCTAssertEqual(model.state, .ready)
        XCTAssertEqual(recorder.moments.count, 2)
    }

    func testTheMemoryKeepsOnlyTheNewestHours() async {
        let recorder = Recorder()
        let model = model(KundliSnapshotTests.shotChart, recorder)
        let first = day(2000, 1, 1)
        let days = (0...TransitModel.cacheLimit).map { Calendar(identifier: .gregorian).date(byAdding: .day, value: $0, to: first)! }
        for day in days { await model.pick(day) }
        XCTAssertEqual(recorder.moments.count, TransitModel.cacheLimit + 1)
        // The newest is still kept; the oldest was dropped.
        await model.pick(days[TransitModel.cacheLimit])
        XCTAssertEqual(recorder.moments.count, TransitModel.cacheLimit + 1)
        await model.pick(days[0])
        XCTAssertEqual(recorder.moments.count, TransitModel.cacheLimit + 2)
    }

    // MARK: - Saying which day is showing

    func testNoLineWhenTheSkyIsTheDayAsked() async {
        let model = model()
        await model.today()
        XCTAssertNil(model.olderSky)
    }

    func testAFailureOverAnOlderSkySaysWhichDayIsShowing() async {
        let recorder = Recorder()
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        recorder.answer = { _ in throw Offline() }
        await model.step(days: 1)
        XCTAssertEqual(model.olderSky, .offline(showing: date("2026-12-20T06:30:00Z")))
    }

    func testANewDayLoadingOverAnOlderSkySaysSo() async {
        let held = Held()
        let model = TransitModel(chart: KundliSnapshotTests.shotChart, timeZone: kolkata,
                                 fetch: { try await held.fetch($0) }, now: { [now] in now })
        let first = Task { await model.today() }
        await waitFor(held, count: 1)
        XCTAssertNil(model.olderSky, "nothing older to show yet")
        await held.answer(0, with: .success(Self.sky()))
        await first.value
        let next = Task { await model.step(days: 1) }
        await waitFor(held, count: 2)
        XCTAssertEqual(model.olderSky, .loading(day: date("2026-12-21T06:30:00Z")))
        await held.answer(1, with: .success(Self.sky(moon: "Leo")))
        await next.value
        XCTAssertNil(model.olderSky)
    }

    func testTryingAgainOverAKeptSkyFetchesTheDayInTheRow() async {
        let recorder = Recorder()
        let model = model(KundliSnapshotTests.shotChart, recorder)
        await model.today()
        recorder.answer = { _ in throw Offline() }
        await model.step(days: 1)
        recorder.answer = { _ in TransitModelTests.sky(moon: "Leo") }
        await model.load()
        XCTAssertEqual(recorder.moments.last, date("2026-12-21T06:30:00Z"))
        XCTAssertEqual(model.sky, Self.sky(moon: "Leo"))
        XCTAssertEqual(model.state, .ready)
        XCTAssertNil(model.olderSky)
    }

    /// Today was loaded, the hour turns, the app comes back: the same day is
    /// fetched again, and the screen says nothing while it comes or if it fails.
    func testRefreshingTheSameDaySaysNothing() async {
        let held = Held()
        let clock = Clock(now)
        let model = TransitModel(chart: KundliSnapshotTests.shotChart, timeZone: kolkata,
                                 fetch: { try await held.fetch($0) }, now: { clock.now })
        let first = Task { await model.load() }
        await waitFor(held, count: 1)
        await held.answer(0, with: .success(Self.sky()))
        await first.value
        clock.now = now.addingTimeInterval(50 * 60)
        let again = Task { await model.load() }
        await waitFor(held, count: 2)
        XCTAssertEqual(model.state, .loading)
        XCTAssertNil(model.olderSky)
        await held.answer(1, with: .failure(Offline()))
        await again.value
        XCTAssertEqual(model.state, .offline)
        XCTAssertNil(model.olderSky, "the sky shown is the day asked for")
    }

    func testTheLineIsTheSameEachTimeItIsRead() async {
        let held = Held()
        let clock = Clock(now)
        let model = TransitModel(chart: KundliSnapshotTests.shotChart, timeZone: kolkata,
                                 fetch: { try await held.fetch($0) }, now: { clock.now })
        let back = Task { await model.step(days: -1) }
        await waitFor(held, count: 1)
        await held.answer(0, with: .success(Self.sky()))
        await back.value
        let today = Task { await model.today() }
        await waitFor(held, count: 2)
        let first = model.olderSky
        clock.now = now.addingTimeInterval(1)
        XCTAssertEqual(model.olderSky, first)
        XCTAssertEqual(first, .loading(day: date("2026-12-20T06:30:00Z")))
        await held.answer(1, with: .success(Self.sky()))
        await today.value
    }

    // MARK: - Today follows the clock

    /// A clock the test moves.
    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Date
        init(_ value: Date) { self.value = value }
        var now: Date {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    func testTodayFetchesAgainOnlyOnceTheHourHasTurned() async {
        let recorder = Recorder()
        let clock = Clock(now)
        let model = TransitModel(chart: KundliSnapshotTests.shotChart, timeZone: kolkata,
                                 fetch: { try recorder.fetch($0) }, now: { clock.now })
        await model.load()
        clock.now = now.addingTimeInterval(30 * 60)   // 10:45, the same hour
        await model.load()
        XCTAssertEqual(recorder.moments.count, 1)
        clock.now = now.addingTimeInterval(50 * 60)   // 11:05, the next hour
        await model.load()
        XCTAssertEqual(recorder.moments.count, 2)
        XCTAssertEqual(model.skyMoment, clock.now)
    }

    // MARK: - Answers out of order

    /// Holds every fetch until the test answers it.
    private actor Held {
        private var waiting: [(Date, CheckedContinuation<TransitSky, Error>)] = []
        var count: Int { waiting.count }

        func fetch(_ moment: Date) async throws -> TransitSky {
            try await withCheckedThrowingContinuation { waiting.append((moment, $0)) }
        }

        func answer(_ index: Int, with result: Result<TransitSky, Error>) {
            waiting[index].1.resume(with: result)
        }

        func moment(_ index: Int) -> Date { waiting[index].0 }
    }

    private func waitFor(_ held: Held, count: Int) async {
        for _ in 0..<1_000 {
            if await held.count >= count { return }
            await Task.yield()
        }
        XCTFail("the fetch was not asked for")
    }

    func testALateAnswerNeverReplacesANewerDay() async {
        let held = Held()
        let model = TransitModel(chart: KundliSnapshotTests.shotChart, timeZone: kolkata,
                                 fetch: { try await held.fetch($0) }, now: { [now] in now })
        var tasks: [Task<Void, Never>] = []
        for n in 1...3 {
            tasks.append(Task { await model.step(days: 1) })
            await waitFor(held, count: n)
        }
        // The third day answers first, then the first two.
        await held.answer(2, with: .success(Self.sky(moon: "Capricorn")))
        await held.answer(0, with: .success(Self.sky(moon: "Scorpio")))
        await held.answer(1, with: .success(Self.sky(moon: "Sagittarius")))
        for task in tasks { await task.value }
        XCTAssertEqual(model.moment, date("2026-12-23T06:30:00Z"))
        XCTAssertEqual(model.sky, Self.sky(moon: "Capricorn"))
        XCTAssertEqual(model.state, .ready)
        let last = await held.moment(2)
        XCTAssertEqual(model.skyMoment, last)
    }

    func testALateFailureNeverMarksANewerDayOffline() async {
        let held = Held()
        let model = TransitModel(chart: KundliSnapshotTests.shotChart, timeZone: kolkata,
                                 fetch: { try await held.fetch($0) }, now: { [now] in now })
        let one = Task { await model.step(days: 1) }
        await waitFor(held, count: 1)
        let two = Task { await model.step(days: 1) }
        await waitFor(held, count: 2)
        await held.answer(1, with: .success(Self.sky(moon: "Leo")))
        await held.answer(0, with: .failure(Offline()))
        await one.value
        await two.value
        XCTAssertEqual(model.state, .ready)
        XCTAssertEqual(model.sky, Self.sky(moon: "Leo"))
    }

    // MARK: - Words

    func testTheDateRowSaysTodayWithoutADay() {
        let start = AppLanguage.shared.code
        defer { AppLanguage.shared.apply(code: start) }
        AppLanguage.shared.apply(code: "en")
        XCTAssertEqual(TransitScreen.dateText(nil, timeZone: kolkata), "Today")
        XCTAssertTrue(TransitScreen.dateText(date("2027-03-05T06:30:00Z"), timeZone: kolkata).contains("2027"))
        AppLanguage.shared.apply(code: "hi")
        XCTAssertEqual(TransitScreen.dateText(nil, timeZone: kolkata), "आज")
    }

    // MARK: - Pictures

    /// Writes PNGs into `CHART_SHOTS_DIR`; does nothing without it. The birth
    /// is the invented one in `lib/charts/fixtures`; the sky is invented too.
    func testWritesPicturesWhenAsked() async throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        let known = try fixture("chart-set").chart
        let unknown = try fixture("chart-set-time-unknown").chart
        let sky = TransitSky(at: "2026-12-20T10:15:00Z", planets: [
            TransitPlanet(name: "Sun", sign: "Sagittarius", degree: 4.2, retrograde: false, nakshatra: "Mula"),
            TransitPlanet(name: "Moon", sign: "Pisces", degree: 18.0, retrograde: false, nakshatra: "Revati"),
            TransitPlanet(name: "Mars", sign: "Libra", degree: 22.1, retrograde: false, nakshatra: "Vishakha"),
            TransitPlanet(name: "Mercury", sign: "Scorpio", degree: 27.9, retrograde: true, nakshatra: "Jyeshtha"),
            TransitPlanet(name: "Jupiter", sign: "Cancer", degree: 2.4, retrograde: true, nakshatra: "Punarvasu"),
            TransitPlanet(name: "Venus", sign: "Scorpio", degree: 11.3, retrograde: false, nakshatra: "Anuradha"),
            TransitPlanet(name: "Saturn", sign: "Pisces", degree: 1.6, retrograde: false, nakshatra: "Purva Bhadrapada"),
            TransitPlanet(name: "Rahu", sign: "Aquarius", degree: 19.8, retrograde: true, nakshatra: "Shatabhisha"),
            TransitPlanet(name: "Ketu", sign: "Leo", degree: 19.8, retrograde: true, nakshatra: "Purva Phalguni"),
        ])
        func loaded(_ chart: NatalChart, fails: Bool = false) async -> TransitModel {
            let model = TransitModel(chart: chart, timeZone: kolkata,
                                     fetch: { _ in if fails { throw Offline() }; return sky }, now: { [now] in now })
            await model.today()
            return model
        }
        // The chart set is not used here; a store that never answers stands in.
        let store = ChartSetStore(
            cache: ChartSetCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")),
            fetch: { throw Offline() })
        func page(_ chart: NatalChart, _ model: TransitModel) -> some View {
            ChartScreen(id: .transit, chart: chart, store: store, script: .followingLanguage,
                        keyStartsOpen: true, transit: model).page
                .fixedSize(horizontal: false, vertical: true)
        }
        func shoot(_ name: String, _ chart: NatalChart, _ model: TransitModel) throws {
            try KundliSnapshotTests.shoot(name, width: 390, page(chart, model))
        }
        try await inLanguage("en") {
            try shoot("transit-today.png", known, await loaded(known))

            let picked = await loaded(known)
            await picked.pick(day(2027, 3, 5))
            try shoot("transit-picked.png", known, picked)

            let moon = await loaded(known)
            moon.reference = .moon
            try shoot("transit-moon.png", known, moon)

            try shoot("transit-time-unknown.png", unknown, await loaded(unknown))

            // Today's sky arrives; the picked day's (after 15 January 2027) does not.
            let lastKept = TransitModel(chart: known, timeZone: kolkata, fetch: { moment in
                if moment > Date(timeIntervalSince1970: 1_800_000_000) { throw Offline() }
                return sky
            }, now: { [now] in now })
            await lastKept.today()
            await lastKept.pick(day(2027, 3, 5))
            XCTAssertEqual(lastKept.state, .offline)
            try shoot("transit-offline-last.png", known, lastKept)

            try shoot("transit-offline-none.png", known, await loaded(known, fails: true))

            // Today's sky is drawn while the next day's is held.
            let held = Held()
            let loading = TransitModel(chart: known, timeZone: kolkata,
                                       fetch: { try await held.fetch($0) }, now: { [now] in now })
            let first = Task { await loading.today() }
            await waitFor(held, count: 1)
            await held.answer(0, with: .success(sky))
            await first.value
            let next = Task { await loading.step(days: 1) }
            await waitFor(held, count: 2)
            XCTAssertEqual(loading.olderSky, .loading(day: date("2026-12-21T06:30:00Z")))
            try shoot("transit-loading-over.png", known, loading)
            await held.answer(1, with: .success(sky))
            await next.value
        }
        try await inLanguage("en") {
            // The text actions with their hit areas tinted: each at least 44 by 44.
            try KundliSnapshotTests.shoot("transit-targets.png", width: 390, VStack(alignment: .leading, spacing: 24) {
                TransitLink(title: L10n.string("Back to today"), systemImage: "arrow.uturn.backward",
                            tint: Theme.accent, showsTarget: true) {}
                TransitLink(title: L10n.string("Try again"), showsTarget: true) {}
            }.padding(30))
        }
        try await inLanguage("gu") {
            try KundliSnapshotTests.shoot("transit-targets-gu.png", width: 390,
                TransitLink(title: L10n.string("Back to today"), systemImage: "arrow.uturn.backward",
                            tint: Theme.accent, showsTarget: true) {}.padding(30))
        }
        try await inLanguage("hi") {
            try shoot("transit-hi.png", known, await loaded(known))
        }
        // The date row and the list heading as phones in India and the United
        // States write them, and in Hindi.
        let device = AppLanguage.shared.device
        defer { AppLanguage.shared.device = device }
        for (name, code, region) in [("dates-en-in.png", "en", "en_IN"), ("dates-en-us.png", "en", "en_US"),
                                     ("dates-hi.png", "hi", "hi_IN")] {
            AppLanguage.shared.device = Locale(identifier: region)
            try await inLanguage(code) {
                let picked = await loaded(known)
                await picked.pick(day(2027, 3, 5))
                try shoot(name, known, picked)
            }
        }
        try await inLanguage("gu") {
            try shoot("transit-gu.png", known, await loaded(known))
        }
    }

    private func fixture(_ name: String) throws -> ChartSet {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("lib/charts/fixtures/\(name).json")
        return try JSONDecoder().decode(ChartSet.self, from: Data(contentsOf: url))
    }

    /// Runs `body` with the app in `code`, then puts the language back.
    private func inLanguage(_ code: String, _ body: () async throws -> Void) async rethrows {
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
        try await body()
    }
}
