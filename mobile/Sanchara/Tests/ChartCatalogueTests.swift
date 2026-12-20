import XCTest
@testable import Sanchara

final class ChartCatalogueTests: XCTestCase {

    private struct Catalog: Decodable {
        let strings: [String: Entry]
        struct Entry: Decodable {}
    }

    private func catalogKeys() throws -> Set<String> {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localizable.xcstrings")
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        return Set(catalog.strings.keys)
    }

    private var everyID: [ChartID] {
        var ids = ChartCatalogue.main
        ids += ChartCatalogue.divisional.map { ChartID.varga($0) }
        for row in ChartCatalogue.explore {
            switch row {
            case .divisional: break
            case .chart(let id): ids.append(id)
            }
        }
        return ids
    }

    func testEveryListedChartHasItsWordsInTheCatalogue() throws {
        let keys = try catalogKeys()
        for id in everyID {
            let entry = ChartCatalogue.entry(id)
            XCTAssertEqual(entry.id, id)
            XCTAssertTrue(keys.contains(entry.titleKey), "title missing: \(entry.titleKey)")
            XCTAssertTrue(keys.contains(entry.aboutKey), "about missing: \(entry.aboutKey)")
            XCTAssertFalse(entry.traditional.isEmpty)
        }
    }

    func testBhinnaAboutIsInTheCatalogueAndTitleIsThePlanet() throws {
        let entry = ChartCatalogue.entry(.bhinna("Jupiter"))
        XCTAssertTrue(try catalogKeys().contains(entry.aboutKey))
        XCTAssertEqual(entry.traditional, "Bhinnashtakavarga")
        XCTAssertEqual(entry.title, ChartPlanet.name(english: "Jupiter", in: .followingLanguage))
    }

    func testExploreOrder() {
        XCTAssertEqual(ChartCatalogue.explore, [
            .divisional, .chart(.sarva), .chart(.sudarshan), .chart(.chalit),
            .chart(.sun), .chart(.transit), .chart(.dasha),
        ])
        XCTAssertEqual(ChartCatalogue.main, [.birth, .moon, .varga("D9")])
    }

    func testFlags() {
        XCTAssertTrue(ChartCatalogue.entry(.birth).needsBirthTime)
        XCTAssertTrue(ChartCatalogue.entry(.varga("D10")).needsBirthTime)
        XCTAssertTrue(ChartCatalogue.entry(.bhinna("Sun")).needsBirthTime)
        XCTAssertTrue(ChartCatalogue.entry(.sudarshan).needsBirthTime)
        XCTAssertFalse(ChartCatalogue.entry(.moon).needsBirthTime)
        XCTAssertFalse(ChartCatalogue.entry(.sun).needsBirthTime)
        XCTAssertFalse(ChartCatalogue.entry(.transit).needsBirthTime)
        XCTAssertFalse(ChartCatalogue.entry(.dasha).needsBirthTime)

        for id in [ChartID.birth, .moon, .varga("D2"), .sarva, .bhinna("Mars"), .dasha] {
            XCTAssertTrue(ChartCatalogue.entry(id).canAsk, "\(id)")
        }
        for id in [ChartID.sun, .sudarshan, .chalit, .transit] {
            XCTAssertFalse(ChartCatalogue.entry(id).canAsk, "\(id)")
        }
    }

    func testAvailability() {
        XCTAssertEqual(ChartCatalogue.availability(.varga("D7"), timeKnown: false, hasSet: true), .needsBirthTime)
        XCTAssertEqual(ChartCatalogue.availability(.chalit, timeKnown: true, hasSet: false), .needsConnection)
        XCTAssertEqual(ChartCatalogue.availability(.varga("D9"), timeKnown: true, hasSet: false), .needsConnection)
        XCTAssertEqual(ChartCatalogue.availability(.sun, timeKnown: false, hasSet: false), .open)
        XCTAssertEqual(ChartCatalogue.availability(.moon, timeKnown: true, hasSet: false), .open)
        XCTAssertEqual(ChartCatalogue.availability(.varga("D9"), timeKnown: true, hasSet: true), .open)
    }

    func testWithheldComesFirst() {
        ChartCatalogue.withheld = [.varga("D60")]
        defer { ChartCatalogue.withheld = [] }
        XCTAssertEqual(ChartCatalogue.availability(.varga("D60"), timeKnown: false, hasSet: false), .withheld)
        XCTAssertEqual(ChartCatalogue.availability(.varga("D9"), timeKnown: true, hasSet: true), .open)
    }
}
