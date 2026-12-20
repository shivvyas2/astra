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
        guard let data = try? JSONEncoder().encode(Stored(key: key, set: set)) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Nil when there is no file, it is an older format, or it is for another chart.
    func load(key: String) -> ChartSet? {
        guard let data = try? Data(contentsOf: file),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.key == key else { return nil }
        return stored.set
    }

    func clear() { try? FileManager.default.removeItem(at: file) }
}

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
    /// The birth chart `set` belongs to.
    private var shown: String?

    init(cache: ChartSetCache = .shared,
         fetch: @escaping @Sendable () async throws -> ChartSet = SancharaAPI.chartSet) {
        self.cache = cache
        self.fetch = fetch
    }

    /// The set, only if it belongs to `chart`: a chart that just changed is
    /// never drawn from the previous chart's set.
    func set(for chart: NatalChart) -> ChartSet? {
        shown == KundliReveal.key(for: chart) ? set : nil
    }

    func load(for chart: NatalChart) async {
        let key = KundliReveal.key(for: chart)
        wanted = key
        if fetching == key { return }
        let before = state

        if shown != key {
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
            let own = KundliReveal.key(for: fresh.chart)
            cache.save(fresh, key: own)
            set = fresh
            shown = own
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
            state = set == nil ? .offline : .ready
        }
    }
}
