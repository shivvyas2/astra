import XCTest
@testable import Sanchara

final class ChartSetTests: XCTestCase {

    private func load(_ name: String) throws -> ChartSet {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("lib/charts/fixtures/\(name).json")
        return try JSONDecoder().decode(ChartSet.self, from: Data(contentsOf: url))
    }

    func testFullFixtureDecodes() throws {
        let set = try load("chart-set")
        XCTAssertTrue(set.timeKnown)
        XCTAssertEqual(set.vargas.map(\.varga),
                       ["D2", "D3", "D4", "D7", "D9", "D10", "D12", "D16", "D20", "D24", "D27", "D30", "D40", "D45", "D60"])
        XCTAssertEqual(set.ashtakavarga!.sarva.reduce(0, +), 337)
        XCTAssertEqual(set.chalit!.houses.count, 12)
        XCTAssertNotNil(set.varga("D9"))
        XCTAssertNil(set.varga("D99"))
    }

    func testTimeUnknownFixtureDecodes() throws {
        let set = try load("chart-set-time-unknown")
        XCTAssertFalse(set.timeKnown)
        XCTAssertEqual(set.vargas, [])
        XCTAssertNil(set.ashtakavarga)
        XCTAssertNil(set.chalit)
    }

    func testVargaNatalKeepsBirthDegrees() throws {
        let set = try load("chart-set")
        let d9 = try XCTUnwrap(set.varga("D9"))
        let chart = d9.natal(from: set.chart)
        XCTAssertEqual(chart.planets.count, 9)
        XCTAssertEqual(chart.ascendant.sign, d9.ascendant)
        XCTAssertEqual(chart.ascendant.degree, 0)
        XCTAssertNil(chart.derived)
        for p in chart.planets {
            let v = try XCTUnwrap(d9.planets.first { $0.name == p.name })
            let b = try XCTUnwrap(set.chart.planets.first { $0.name == p.name })
            XCTAssertEqual(p.house, v.house)
            XCTAssertEqual(p.sign, v.sign)
            XCTAssertEqual(p.degree, b.degree)
            XCTAssertEqual(p.nakshatra, b.nakshatra)
        }
    }

    func testChalitChangesHouseOnlyForMovedPlanets() throws {
        let set = try load("chart-set")
        let chalit = try XCTUnwrap(set.chalit)
        let chart = chalit.natal(from: set.chart)
        XCTAssertEqual(chart.ascendant, set.chart.ascendant)
        for p in chart.planets {
            let c = try XCTUnwrap(chalit.planets.first { $0.name == p.name })
            let b = try XCTUnwrap(set.chart.planets.first { $0.name == p.name })
            XCTAssertEqual(p.sign, b.sign)
            XCTAssertEqual(p.degree, b.degree)
            XCTAssertEqual(p.house, c.house)
            if !c.moved { XCTAssertEqual(p.house, b.house) }
        }
    }
}
