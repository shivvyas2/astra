import XCTest
@testable import Sanchara

@MainActor
final class ChartSetStoreTests: XCTestCase {

    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("chartset-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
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

    /// The fixture, and the same set cast for a different birth chart.
    private func two() throws -> (ChartSet, ChartSet) {
        let a = try fixture("chart-set")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as? [String: Any])
        var chart = try XCTUnwrap(json["chart"] as? [String: Any])
        var asc = try XCTUnwrap(chart["ascendant"] as? [String: Any])
        asc["degree"] = ((asc["degree"] as? Double) ?? 0) + 7
        chart["ascendant"] = asc
        json["chart"] = chart
        let b = try JSONDecoder().decode(ChartSet.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNotEqual(KundliReveal.key(for: a.chart), KundliReveal.key(for: b.chart))
        return (a, b)
    }

    private struct Offline: Error {}

    /// A fetch the test releases by hand.
    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var waiting: [CheckedContinuation<ChartSet, Error>] = []
        private(set) var calls = 0
        func mark() { lock.lock(); calls += 1; lock.unlock() }
        func fetch() async throws -> ChartSet {
            try await withCheckedThrowingContinuation { c in
                lock.lock(); calls += 1; waiting.append(c); lock.unlock()
            }
        }
        func release(_ index: Int, with set: ChartSet) {
            lock.lock(); let c = waiting[index]; lock.unlock()
            c.resume(returning: set)
        }
    }

    func testCachedSetShowsBeforeFetchReturnsThenIsReplaced() async throws {
        let (a, _) = try two()
        let cache = ChartSetCache(directory: dir)
        cache.save(a, key: KundliReveal.key(for: a.chart))
        let gate = Gate()
        let store = ChartSetStore(cache: cache, fetch: { try await gate.fetch() })

        let task = Task { await store.load(for: a.chart) }
        while gate.calls == 0 { await Task.yield() }
        XCTAssertEqual(store.set, a)
        XCTAssertEqual(store.state, .ready)

        let fresh = try fixture("chart-set")
        gate.release(0, with: fresh)
        await task.value
        XCTAssertEqual(store.set, fresh)
        XCTAssertEqual(cache.load(key: KundliReveal.key(for: fresh.chart)), fresh)
    }

    func testCachedSetOfAnotherBirthChartIsNotShown() async throws {
        let (a, b) = try two()
        let cache = ChartSetCache(directory: dir)
        cache.save(a, key: KundliReveal.key(for: a.chart))
        XCTAssertNil(cache.load(key: KundliReveal.key(for: b.chart)))
        let gate = Gate()
        let store = ChartSetStore(cache: cache, fetch: { try await gate.fetch() })

        let task = Task { await store.load(for: b.chart) }
        while gate.calls == 0 { await Task.yield() }
        XCTAssertNil(store.set)
        XCTAssertEqual(store.state, .loading)
        gate.release(0, with: b)
        await task.value
        XCTAssertEqual(store.set, b)
    }

    func testFailingFetchWithNothingCachedIsOffline() async throws {
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { throw Offline() })
        let a = try fixture("chart-set")
        await store.load(for: a.chart)
        XCTAssertNil(store.set)
        XCTAssertEqual(store.state, .offline)
    }

    /// A screen that goes away cancels its fetch; that is not being offline.
    func testCancelledFetchWithNothingCachedLeavesTheStateAsItWas() async throws {
        let a = try fixture("chart-set")
        let started = Gate()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: {
            started.mark()
            try await Task.sleep(for: .seconds(30))
            throw Offline()
        })
        XCTAssertEqual(store.state, .idle)
        let task = Task { await store.load(for: a.chart) }
        while started.calls == 0 { await Task.yield() }
        task.cancel()
        await task.value
        XCTAssertNil(store.set)
        XCTAssertEqual(store.state, .idle)
    }

    func testCancelledFetchByURLSessionIsNotOfflineEither() async throws {
        let a = try fixture("chart-set")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { throw URLError(.cancelled) })
        await store.load(for: a.chart)
        XCTAssertEqual(store.state, .idle)
    }

    /// The earlier chart's `.ready` is not this chart's: a cancelled fetch for
    /// a chart with nothing to show leaves the store idle, not ready and empty.
    func testCancelledFetchAfterAnotherChartsSetIsIdle() async throws {
        let (a, b) = try two()
        let calls = Gate()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: {
            calls.mark()
            if calls.calls == 1 { return a }
            try await Task.sleep(for: .seconds(30))
            throw Offline()
        })
        await store.load(for: a.chart)
        XCTAssertEqual(store.state, .ready)
        let task = Task { await store.load(for: b.chart) }
        while calls.calls < 2 { await Task.yield() }
        task.cancel()
        await task.value
        XCTAssertNil(store.set)
        XCTAssertEqual(store.state, .idle)
    }

    func testCancelledFetchKeepsAnEarlierOffline() async throws {
        let a = try fixture("chart-set")
        let calls = Gate()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: {
            calls.mark()
            if calls.calls == 1 { throw Offline() }
            throw URLError(.cancelled)
        })
        await store.load(for: a.chart)
        XCTAssertEqual(store.state, .offline)
        await store.load(for: a.chart)
        XCTAssertEqual(store.state, .offline)
    }

    func testTheSetIsOnlyGivenForItsOwnChart() async throws {
        let (a, b) = try two()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { a })
        await store.load(for: a.chart)
        XCTAssertEqual(store.set(for: a.chart), a)
        XCTAssertNil(store.set(for: b.chart))
    }

    // MARK: - The server's chart is newer than the phone's

    /// The server rewrote a stale chart: the set it returns is for A′, asked
    /// for by A. It belongs to A's request, so `.ready` still means a set.
    func testASetForANewerChartStillAnswersTheChartThatAskedForIt() async throws {
        let (a, newer) = try two()
        let cache = ChartSetCache(directory: dir)
        let calls = Gate()
        let store = ChartSetStore(cache: cache, fetch: { calls.mark(); return newer })
        await store.load(for: a.chart)
        XCTAssertEqual(store.state, .ready)
        XCTAssertEqual(store.set(for: a.chart), newer)
        XCTAssertTrue(store.chartIsOutOfDate)

        // Saved under the set's own chart, never under A's.
        XCTAssertEqual(cache.load(key: KundliReveal.key(for: newer.chart)), newer)
        XCTAssertNil(cache.load(key: KundliReveal.key(for: a.chart)))

        // The reloaded profile brings A′: the set shows at once, with no second fetch.
        await store.load(for: newer.chart)
        XCTAssertEqual(store.set(for: newer.chart), newer)
        XCTAssertEqual(store.state, .ready)
        XCTAssertFalse(store.chartIsOutOfDate)
        XCTAssertEqual(calls.calls, 1)
    }

    func testASetForANewerChartIsNotGivenToAnUnrelatedChart() async throws {
        let (a, newer) = try two()
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as? [String: Any])
        var chart = try XCTUnwrap(json["chart"] as? [String: Any])
        var asc = try XCTUnwrap(chart["ascendant"] as? [String: Any])
        asc["degree"] = ((asc["degree"] as? Double) ?? 0) + 3
        chart["ascendant"] = asc
        json["chart"] = chart
        let unrelated = try JSONDecoder().decode(ChartSet.self, from: JSONSerialization.data(withJSONObject: json))
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { newer })
        await store.load(for: a.chart)
        XCTAssertNil(store.set(for: unrelated.chart))
    }

    func testAMatchingSetIsNotOutOfDate() async throws {
        let a = try fixture("chart-set")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { a })
        await store.load(for: a.chart)
        XCTAssertFalse(store.chartIsOutOfDate)
    }

    // MARK: - What the chart area shows

    /// Loading only while a fetch for this chart runs; with no set and no
    /// fetch, idle (nothing tried), never loading.
    func testTheChartAreaIsLoadingOnlyWhileAFetchRuns() async throws {
        let (a, b) = try two()
        let gate = Gate()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { try await gate.fetch() })
        XCTAssertEqual(store.state(for: a.chart), .idle, "idle with nothing running is not loading")
        let task = Task { await store.load(for: a.chart) }
        while gate.calls == 0 { await Task.yield() }
        XCTAssertEqual(store.state(for: a.chart), .loading)
        XCTAssertEqual(store.state(for: b.chart), .idle)
        gate.release(0, with: a)
        await task.value
        XCTAssertEqual(store.state(for: a.chart), .ready)
        XCTAssertEqual(store.state(for: b.chart), .idle, "ready, but not for this chart")
    }

    /// A second caller for the same chart joins the fetch in flight: one
    /// fetch, and cancelling the second caller leaves the first untouched.
    /// The Explore more screens rely on this to start loads freely.
    func testASecondCallerJoinsTheFetchAndCannotCancelIt() async throws {
        let (a, _) = try two()
        let gate = Gate()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { try await gate.fetch() })
        let first = Task { await store.load(for: a.chart) }
        while gate.calls == 0 { await Task.yield() }
        let second = Task { await store.load(for: a.chart) }
        second.cancel()
        await second.value
        XCTAssertEqual(gate.calls, 1)
        XCTAssertEqual(store.state(for: a.chart), .loading, "the first fetch is still running")
        gate.release(0, with: a)
        await first.value
        XCTAssertEqual(gate.calls, 1)
        XCTAssertEqual(store.state(for: a.chart), .ready)
        XCTAssertEqual(store.set(for: a.chart), a)
    }

    /// Only a fetch that failed for this chart says offline; another chart
    /// has still not been tried.
    func testOnlyAFailedFetchIsOffline() async throws {
        let (a, b) = try two()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { throw URLError(.notConnectedToInternet) })
        await store.load(for: a.chart)
        XCTAssertEqual(store.state(for: a.chart), .offline)
        XCTAssertEqual(store.state(for: b.chart), .idle)
    }

    func testFailingFetchWithCachedSetStaysReady() async throws {
        let a = try fixture("chart-set")
        let cache = ChartSetCache(directory: dir)
        cache.save(a, key: KundliReveal.key(for: a.chart))
        let store = ChartSetStore(cache: cache, fetch: { throw Offline() })
        await store.load(for: a.chart)
        XCTAssertEqual(store.set, a)
        XCTAssertEqual(store.state, .ready)
    }

    func testClearRemovesTheFile() throws {
        let a = try fixture("chart-set")
        let cache = ChartSetCache(directory: dir)
        let key = KundliReveal.key(for: a.chart)
        cache.save(a, key: key)
        XCTAssertNotNil(cache.load(key: key))
        cache.clear()
        XCTAssertNil(cache.load(key: key))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("chartset.json").path))
    }

    func testUndecodableFileIsNoCache() throws {
        try Data("{\"old\":true}".utf8).write(to: dir.appendingPathComponent("chartset.json"))
        XCTAssertNil(ChartSetCache(directory: dir).load(key: "anything"))
    }

    func testSecondLoadForSameChartDoesNotStartSecondFetch() async throws {
        let (a, _) = try two()
        let gate = Gate()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { try await gate.fetch() })
        let first = Task { await store.load(for: a.chart) }
        while gate.calls == 0 { await Task.yield() }
        await store.load(for: a.chart)
        XCTAssertEqual(gate.calls, 1)
        gate.release(0, with: a)
        await first.value
        XCTAssertEqual(store.set, a)
    }

    func testFetchReturningAfterChartChangedDoesNotOverwriteNewerSet() async throws {
        let (a, b) = try two()
        let gate = Gate()
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { try await gate.fetch() })
        let first = Task { await store.load(for: a.chart) }
        while gate.calls < 1 { await Task.yield() }
        let second = Task { await store.load(for: b.chart) }
        while gate.calls < 2 { await Task.yield() }

        gate.release(1, with: b)
        await second.value
        XCTAssertEqual(store.set, b)

        gate.release(0, with: a)
        await first.value
        XCTAssertEqual(store.set, b)
        XCTAssertEqual(store.state, .ready)
    }

    // MARK: a version this build does not know

    private func versioned(_ set: ChartSet, _ version: Int) throws -> ChartSet {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(set)) as? [String: Any])
        json["version"] = version
        return try JSONDecoder().decode(ChartSet.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testAVersionTwoSetDecodesButIsNotSupported() throws {
        let one = try fixture("chart-set")
        XCTAssertEqual(one.version, 1)
        XCTAssertTrue(one.isSupported)
        let two = try versioned(one, 2)
        XCTAssertEqual(two.version, 2)
        XCTAssertFalse(two.isSupported)
    }

    func testAVersionTwoSetFromTheServerIsTreatedAsNoSet() async throws {
        let one = try fixture("chart-set")
        let two = try versioned(one, 2)
        let cache = ChartSetCache(directory: dir)
        let store = ChartSetStore(cache: cache, fetch: { two })
        await store.load(for: one.chart)
        XCTAssertNil(store.set)
        XCTAssertEqual(store.state, .offline, "the same state as a set that could not be loaded")
        XCTAssertNil(cache.load(key: KundliReveal.key(for: one.chart)), "never written to the cache")
    }

    func testACachedVersionTwoSetIsIgnored() throws {
        let one = try fixture("chart-set")
        let two = try versioned(one, 2)
        let key = KundliReveal.key(for: one.chart)
        let cache = ChartSetCache(directory: dir)
        cache.save(two, key: key)
        XCTAssertNil(cache.load(key: key), "not written")
        // And one already on disk, written by a newer build.
        let stored: [String: Any] = [
            "key": key,
            "set": try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(two))),
        ]
        try JSONSerialization.data(withJSONObject: stored).write(to: dir.appendingPathComponent("chartset.json"))
        XCTAssertNil(cache.load(key: key), "not read")
        cache.save(one, key: key)
        XCTAssertEqual(cache.load(key: key), one, "version 1 is unchanged")
    }

    func testAVersionOneSetStillLoadsAsBefore() async throws {
        let one = try fixture("chart-set")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { one })
        await store.load(for: one.chart)
        XCTAssertEqual(store.set, one)
        XCTAssertEqual(store.state, .ready)
    }
}
