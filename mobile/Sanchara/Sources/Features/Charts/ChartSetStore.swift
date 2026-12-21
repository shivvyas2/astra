import Foundation
import Observation

/// The planets at one moment. Mirrors `GET /api/charts/transit`.
struct TransitSky: Codable, Equatable, Sendable {
    let at: String
    let planets: [TransitPlanet]
}

struct TransitPlanet: Codable, Equatable, Sendable {
    let name: String
    let sign: String
    let degree: Double
    let retrograde: Bool
    let nakshatra: String?
}

extension SancharaAPI {
    /// The whole chart set for the signed-in person. Mirrors `GET /api/charts`.
    static func chartSet() async throws -> ChartSet {
        let req = try await request("api/charts", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(ChartSet.self, from: data)
    }

    /// The planets at an instant. Mirrors `GET /api/charts/transit?at=`.
    static func transit(at date: Date) async throws -> TransitSky {
        guard var components = URLComponents(
            url: AppConfig.apiBaseURL.appendingPathComponent("api/charts/transit"),
            resolvingAgainstBaseURL: false
        ) else { throw APIError.badURL }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(identifier: "UTC")
        components.queryItems = [URLQueryItem(name: "at", value: formatter.string(from: date))]
        guard let url = components.url else { throw APIError.badURL }
        var req = try await request("api/charts/transit", method: "GET")
        req.url = url
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(TransitSky.self, from: data)
    }
}

/// The last chart set on disk, tagged with the birth chart it belongs to so
/// one person's charts are never shown for another. Lives in the app group
/// container beside `ChartCache`; the widget does not read it.
struct ChartSetCache: Sendable {
    static let shared = ChartSetCache(
        directory: FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ChartCache.appGroup
        ) ?? URL.cachesDirectory
    )

    private struct Stored: Codable {
        let key: String
        let set: ChartSet
    }

    private let directory: URL
    private var file: URL { directory.appendingPathComponent("chartset.json") }

    init(directory: URL) { self.directory = directory }

    func save(_ set: ChartSet, key: String) {
        guard set.isSupported, let data = try? JSONEncoder().encode(Stored(key: key, set: set)) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Nil when there is no file, it is an older format, or it is for another chart.
    func load(key: String) -> ChartSet? {
        guard let data = try? Data(contentsOf: file),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.key == key, stored.set.isSupported else { return nil }
        return stored.set
    }

    func clear() { try? FileManager.default.removeItem(at: file) }
}

private struct UnsupportedVersion: Error {}

/// Holds the chart set the Charts tab draws: the cached one at once, then the
/// server's. Never throws and never alerts; `.offline` is for the screen to read.
@Observable @MainActor
final class ChartSetStore {
    enum State: Equatable { case idle, loading, ready, offline }

    private(set) var set: ChartSet?
    private(set) var state: State = .idle

    private let cache: ChartSetCache
    private let fetch: @Sendable () async throws -> ChartSet
    /// The birth chart the screen is asking about now.
    private var wanted: String?
    /// The birth chart a fetch is running for.
    private var fetching: String?
    /// The birth chart `set` was computed from.
    private var shown: String?
    /// The birth chart whose request `set` answered. The server may have
    /// recomputed a stale chart, so this can differ from `shown`.
    private var answered: String?
    /// The chart a set was fetched for in this launch, by its own key: asking
    /// for it again needs no second fetch.
    private var fresh: String?

    /// The phone's chart is older than the server's: the last set fetched
    /// answered a chart it was not computed from. The owner reloads the
    /// profile; the newer chart then finds the set already here.
    private(set) var chartIsOutOfDate = false
    /// The birth chart whose last fetch failed for want of a connection.
    private var failed: String?

    init(cache: ChartSetCache = .shared,
         fetch: @escaping @Sendable () async throws -> ChartSet = SancharaAPI.chartSet) {
        self.cache = cache
        self.fetch = fetch
    }

    /// The set, only if it belongs to `chart`: a chart that just changed is
    /// never drawn from the previous chart's set.
    func set(for chart: NatalChart) -> ChartSet? {
        let key = KundliReveal.key(for: chart)
        return key == shown || key == answered ? set : nil
    }

    /// What a screen should show for `chart`: `.ready` with a set for it,
    /// `.loading` only while a fetch for it is running, `.offline` once a
    /// fetch for it has failed, and `.idle` when none has been tried. Nothing
    /// waits on nothing: the tab's chart area shows its notice for `.idle`,
    /// and the Explore more screens start a fetch.
    func state(for chart: NatalChart) -> State {
        let key = KundliReveal.key(for: chart)
        if set(for: chart) != nil { return .ready }
        if fetching == key { return .loading }
        return failed == key ? .offline : .idle
    }

    func load(for chart: NatalChart) async {
        let key = KundliReveal.key(for: chart)
        wanted = key
        if fetching == key { return }
        let before = state

        // Fetched in this launch for exactly this chart: nothing newer to ask for.
        if fresh == key, shown == key, set != nil {
            answered = key
            chartIsOutOfDate = false
            state = .ready
            return
        }

        if shown != key && answered != key {
            answered = nil
            if let cached = cache.load(key: key) {
                set = cached
                shown = key
            } else {
                set = nil
                shown = nil
            }
        }
        state = set == nil ? .loading : .ready

        fetching = key
        defer { if fetching == key { fetching = nil } }
        do {
            let fresh = try await fetch()
            guard wanted == key else { return }
            // A version this build does not know is no set at all: the same
            // path as a set that could not be loaded.
            guard fresh.isSupported else { throw UnsupportedVersion() }
            // Saved under its own chart's key, so the cache never shows it
            // for a chart it was not computed from.
            let own = KundliReveal.key(for: fresh.chart)
            cache.save(fresh, key: own)
            set = fresh
            shown = own
            answered = key
            self.fresh = own
            chartIsOutOfDate = own != key
            failed = nil
            state = .ready
        } catch {
            guard wanted == key else { return }
            // A screen that went away cancelled the fetch: that says nothing
            // about the connection, so the state is left as it was.
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                // With nothing to show, only an earlier `.offline` is still
                // true; `.ready` or `.loading` may have been another chart's.
                state = set != nil ? .ready : (before == .offline ? .offline : .idle)
                return
            }
            failed = key
            state = set == nil ? .offline : .ready
        }
    }
}
