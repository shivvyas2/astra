import Foundation
import Observation

/// The sky on one day, counted over a birth chart.
///
/// A day is asked for at noon in `timeZone`; no day means now. Each answer is
/// kept in memory under its hour, so stepping back to a day already seen does
/// not fetch again. Only the newest request decides what is shown: an answer
/// for a day the person has already stepped past is kept for later and never
/// drawn over the newer day.
@Observable @MainActor
final class TransitModel {
    enum Reference: Hashable { case lagna, moon }
    /// `.loading` until a sky arrives for the day asked for, and while it is
    /// being fetched; `.offline` only once a fetch for it has failed.
    enum State: Equatable { case loading, ready, offline }

    /// What the houses are counted from. Without a birth time it is always the Moon.
    var reference: Reference
    /// Noon on the chosen day in `timeZone`; nil means now.
    private(set) var day: Date?
    /// The last sky that arrived for a day that was asked for.
    private(set) var sky: TransitSky?
    /// The moment `sky` is for.
    private(set) var skyMoment: Date?
    private(set) var state: State = .loading

    /// How many hours of sky are kept; the oldest is dropped first.
    static let cacheLimit = 64

    let chart: NatalChart
    let timeZone: TimeZone
    private let fetch: @Sendable (Date) async throws -> TransitSky
    private let now: @Sendable () -> Date

    private var cache: [Int: TransitSky] = [:]
    /// Cached hours, oldest first.
    private var cacheOrder: [Int] = []
    /// Hours with a fetch running.
    private var running: Set<Int> = []
    /// The hour the person is looking at now.
    private var wanted: Int?

    init(chart: NatalChart, timeZone: TimeZone = .current,
         fetch: @escaping @Sendable (Date) async throws -> TransitSky = SancharaAPI.transit,
         now: @escaping @Sendable () -> Date = Date.init) {
        self.chart = chart
        self.timeZone = timeZone
        self.fetch = fetch
        self.now = now
        reference = chart.isTimeKnown ? .lagna : .moon
    }

    // MARK: - Days

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Noon on the day `date` falls on, in `timeZone`.
    private func noon(_ date: Date) -> Date {
        var parts = calendar.dateComponents([.year, .month, .day], from: date)
        parts.hour = 12
        return calendar.date(from: parts) ?? date
    }

    private func noon(year: Int, month: Int, day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? now()
    }

    /// 1 January 1900 through 31 December 2100, at noon.
    var range: ClosedRange<Date> {
        noon(year: 1900, month: 1, day: 1)...noon(year: 2100, month: 12, day: 31)
    }

    var moment: Date { day ?? now() }

    /// The day shown, at noon: today's when no day is chosen.
    private var shownNoon: Date { day ?? noon(now()) }

    /// Whether `days` from the day shown is still inside the range.
    func canStep(days: Int) -> Bool {
        guard let target = calendar.date(byAdding: .day, value: days, to: shownNoon) else { return false }
        return range.contains(noon(target))
    }

    /// Without a birth time there is no Lagna to count from.
    var offersReference: Bool { chart.isTimeKnown }

    private var counting: Reference { chart.isTimeKnown ? reference : .moon }

    /// The houses are counted from the Moon: chosen, or for want of a birth time.
    var countsFromMoon: Bool { counting == .moon }

    /// The birth chart, or its Chandra lagna when counting from the Moon.
    var base: NatalChart {
        counting == .lagna ? chart : chart.chandraLagna()
    }

    /// The sky's planets, their houses counted from `base`'s first house.
    var overlay: [ChartPlanet] {
        guard let sky else { return [] }
        let planets = sky.planets.map {
            ChartPlanet(name: $0.name, sign: $0.sign, degree: $0.degree, house: 0,
                        retrograde: $0.retrograde, nakshatra: $0.nakshatra)
        }
        let skyChart = NatalChart(tradition: chart.tradition, ascendant: chart.ascendant, planets: planets,
                                  moonSign: chart.moonSign, sunSign: chart.sunSign, ayanamsa: chart.ayanamsa,
                                  dasha: nil, derived: nil)
        return skyChart.counted(from: base.ascendantRashi, degree: base.ascendant.degree).planets
    }

    /// The sky drawn is not the day in the row: the line under the chart says so.
    /// Days are carried as noon on that day in `timeZone`, so the value is the
    /// same however often it is read.
    enum OlderSky: Equatable {
        /// `day`'s sky is on its way; another day's is drawn meanwhile.
        case loading(day: Date)
        /// `day`'s sky failed; the sky drawn is the one for `showing`.
        case offline(showing: Date)
    }

    /// Nil when there is no sky, when it is the day asked for, and when it is
    /// that day's sky from another hour: refreshing the same day says nothing.
    var olderSky: OlderSky? {
        guard sky != nil, let skyMoment, state != .ready else { return nil }
        let shown = noon(skyMoment)
        guard shown != shownNoon else { return nil }
        return state == .loading ? .loading(day: shownNoon) : .offline(showing: shown)
    }

    // MARK: - Moving

    func pick(_ day: Date) async {
        show(noon(day))
        await load()
    }

    func step(days: Int) async {
        guard let target = calendar.date(byAdding: .day, value: days, to: shownNoon) else { return }
        await pick(target)
    }

    func today() async {
        day = nil
        await load()
    }

    /// Sets the day, held inside the range; today's date means now.
    private func show(_ noon: Date) {
        let held = min(max(noon, range.lowerBound), range.upperBound)
        day = calendar.isDate(held, inSameDayAs: now()) ? nil : held
    }

    // MARK: - Loading

    private static func hour(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 / 3600).rounded(.down))
    }

    /// The sky for the day shown: from memory when this hour has been
    /// fetched, else from the server. Try again calls this too.
    func load() async {
        let moment = moment
        let hour = Self.hour(moment)
        wanted = hour
        if let kept = cache[hour] {
            sky = kept
            skyMoment = moment
            state = .ready
            return
        }
        state = .loading
        // One fetch per hour: a second ask waits on the first's answer.
        guard !running.contains(hour) else { return }
        running.insert(hour)
        defer { running.remove(hour) }
        do {
            let answer = try await fetch(moment)
            keep(answer, hour: hour)
            guard wanted == hour else { return }
            sky = answer
            skyMoment = moment
            state = .ready
        } catch {
            // Anything that is not an answer, a 404 from an older server
            // included, leaves the last sky where it was.
            guard wanted == hour else { return }
            state = .offline
        }
    }

    private func keep(_ sky: TransitSky, hour: Int) {
        if cache[hour] == nil { cacheOrder.append(hour) }
        cache[hour] = sky
        while cacheOrder.count > Self.cacheLimit {
            cache[cacheOrder.removeFirst()] = nil
        }
    }
}
