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
}
