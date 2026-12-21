import SwiftUI
import XCTest
@testable import Sanchara

/// The kundli's pure logic: which rashi lands in which house, how the twelve
/// regions are laid out, and what the chart says when it is asked in words.
///
/// The drawing is not tested. What is tested is everything that could be wrong
/// without looking wrong — a chart with the signs rotated one house off is
/// still a perfectly handsome diagram.
final class KundliTests: XCTestCase {

    private func planet(
        _ name: String,
        sign: String = "Scorpio",
        degree: Double = 14.5,
        house: Int = 1,
        retrograde: Bool = false,
        nakshatra: String? = "Anuradha"
    ) -> ChartPlanet {
        ChartPlanet(
            name: name, sign: sign, degree: degree, house: house,
            retrograde: retrograde, nakshatra: nakshatra
        )
    }

    private func chart(
        ascendant: String = "Scorpio",
        planets: [ChartPlanet] = [],
        dasha: DashaInfo? = nil
    ) -> NatalChart {
        NatalChart(
            tradition: "vedic",
            ascendant: .init(sign: ascendant, degree: 14.5),
            planets: planets,
            moonSign: "Cancer",
            sunSign: "Leo",
            ayanamsa: 24.17,
            dasha: dasha,
            derived: nil
        )
    }

    // MARK: - Rashis in houses

    func testHouseOneHoldsTheLagnaRashi() {
        let houses = chart(ascendant: "Scorpio").houses
        XCTAssertEqual(houses[0].rashi, .vrishchika)
        XCTAssertTrue(houses[0].isLagna)
    }

    func testRashisRunForwardFromTheLagnaAndWrapAtPisces() {
        let houses = chart(ascendant: "Scorpio").houses
        // Vrishchika, Dhanu, Makara, Kumbha, Meena, then back round to Mesha.
        XCTAssertEqual(houses[1].rashi, .dhanu)
        XCTAssertEqual(houses[4].rashi, .meena)
        XCTAssertEqual(houses[5].rashi, .mesha)
        XCTAssertEqual(houses[11].rashi, .tula)
    }

    func testAnAriesLagnaPutsEachRashiInItsOwnNumberedHouse() {
        for house in chart(ascendant: "Aries").houses {
            XCTAssertEqual(house.rashi.number, house.number)
        }
    }

    func testPlanetsAreFiledUnderTheirOwnHouse() {
        let houses = chart(planets: [
            planet("Saturn", house: 7),
            planet("Mars", house: 7),
            planet("Sun", house: 2),
        ]).houses

        XCTAssertEqual(houses[6].planets.map(\.name), ["Saturn", "Mars"])
        XCTAssertEqual(houses[1].planets.map(\.name), ["Sun"])
        XCTAssertTrue(houses[3].planets.isEmpty)
    }

    // MARK: - Formatting

    func testDegreesArePrintedInDegreesAndMinutes() {
        XCTAssertEqual(planet("Sun", degree: 14.5).degreeText, "14°30'")
        XCTAssertEqual(planet("Sun", degree: 0.0).degreeText, "0°00'")
        XCTAssertEqual(planet("Sun", degree: 29.983).degreeText, "29°58'")
    }

    // MARK: - Degrees, marks and a second layer in a house

    private func labels(
        house number: Int, _ count: Int, type: DynamicTypeSize = .large, degrees: Bool = true,
        overlay: [ChartPlanet] = [], marks: [String: [ChartMark]]? = nil
    ) -> KundliLabels {
        let planets = ChartPlanet.order.prefix(count).map { planet($0, house: number) }
        return KundliLabels(
            KundliHouse(number: number, rashi: .mesha, planets: planets),
            script: .english, side: 320, glyphSize: 15, typeSize: type,
            marks: marks, showsDegrees: degrees, overlay: overlay
        )
    }

    func testACrowdedHouseAtAnAccessibilitySizeDropsDegreesButKeepsMarks() {
        let crowded = labels(house: 1, 6, type: .accessibility3, marks: ["Saturn": [.retrograde, .exalted]])
        XCTAssertFalse(crowded.full)
        XCTAssertEqual(crowded.rows.map(\.count), [2, 2, 2])
        XCTAssertNil(crowded.degree(planet("Sun")))
        XCTAssertEqual(crowded.superscript(planet("Saturn")), "↑R")
    }

    func testDegreesShowOnlyInTheOnePerRowLayoutAndOnlyWhenAsked() {
        XCTAssertEqual(labels(house: 1, 2).degree(planet("Sun", degree: 14.5)), "14°30'")
        XCTAssertNil(labels(house: 1, 2, degrees: false).degree(planet("Sun")))
        XCTAssertNil(labels(house: 2, 3).degree(planet("Sun")))
    }

    func testOverlayPlanetsSitOnTheirOwnRowsUnderTheHouseOwn() {
        let transit = [planet("Jupiter", house: 1), planet("Saturn", house: 1)]
        let both = labels(house: 1, 1, overlay: transit)
        XCTAssertEqual(both.rows.map { $0.map(\.name) }, [["Sun"]])
        XCTAssertEqual(both.overlayRows.flatMap { $0 }.map(\.name), ["Jupiter", "Saturn"])
        let onlyTransit = labels(house: 1, 0, overlay: transit)
        XCTAssertTrue(onlyTransit.rows.isEmpty)
        XCTAssertFalse(onlyTransit.overlayRows.isEmpty)
        XCTAssertTrue(labels(house: 1, 2).overlayRows.isEmpty)
    }

    func testTheSecondLayerNeverChangesHowAHouseWritesItsOwnNames() {
        for type in [DynamicTypeSize.large, .accessibility2] {
            for number in 1...12 {
                for count in 0...6 {
                    let before = KundliLabels(
                        KundliHouse(number: number, rashi: .mesha, planets: ChartPlanet.order.prefix(count).map { planet($0, house: number) }),
                        script: .english, side: 320, glyphSize: 15, typeSize: type
                    )
                    let after = labels(house: number, count, type: type, degrees: false)
                    let transit = ChartPlanet.order.map { planet($0, house: number) }
                    for layer in 0...9 {
                        let with = labels(house: number, count, type: type, overlay: Array(transit.prefix(layer)))
                        XCTAssertEqual(with.full, before.full, "house \(number), \(count) own, \(layer) overlay")
                        XCTAssertEqual(with.rows, before.rows)
                        if count > 0 { XCTAssertFalse(with.overlayFull, "the second layer is short beside the house's own") }
                    }
                    XCTAssertEqual(before.full, after.full)
                    XCTAssertEqual(before.size, after.size)
                    XCTAssertEqual(before.offset, after.offset)
                    XCTAssertEqual(before.rows, after.rows)
                }
            }
        }
    }

    func testVoiceOverSaysAPlanetsMarksInWords() {
        let house = chart(planets: [planet("Sun", house: 1), planet("Saturn", house: 1, retrograde: true)]).houses[0]
        XCTAssertEqual(KundliChartView.spoken(house, marks: nil, overlay: []), house.accessibilityLabel)
        let spoken = KundliChartView.spoken(house, marks: ["Sun": [.exalted, .combust], "Saturn": [.retrograde]], overlay: [planet("Moon", house: 1)])
        XCTAssertTrue(spoken.contains("Exalted"))
        XCTAssertTrue(spoken.contains("Too close to the Sun"))
        XCTAssertEqual(spoken.lowercased().components(separatedBy: "retrograde").count - 1, 1, "retrograde is said once")
        XCTAssertTrue(spoken.contains("Moon"))
    }

    func testEveryGrahaHasItsOwnGlyph() {
        let glyphs = ChartFacts.bodyNames.map { planet($0).glyph }
        XCTAssertEqual(Set(glyphs).count, glyphs.count, "two grahas share a glyph")
        XCTAssertFalse(glyphs.contains { $0.count > 1 }, "a glyph fell back to an abbreviation")
    }

    func testSpokenDescriptionNamesEverythingVoiceOverNeeds() {
        let spoken = planet("Saturn", sign: "Pisces", degree: 3.25, house: 5, retrograde: true).spokenDescription
        XCTAssertTrue(spoken.contains("Saturn"))
        XCTAssertTrue(spoken.contains("Pisces"))
        XCTAssertTrue(spoken.contains("3°15'"))
        XCTAssertTrue(spoken.contains("house 5"))
        XCTAssertTrue(spoken.contains("retrograde"))
    }

    func testAnEmptyHouseSaysSoRatherThanReadingAsBlank() {
        let house = chart().houses[3]
        XCTAssertTrue(house.accessibilityLabel.hasSuffix("Empty."))
    }

    // MARK: - Geometry

    func testTheTwelveHousesTileTheSquareExactly() {
        // The four kites are an eighth of the square each, the eight triangles a
        // sixteenth. Together that is the whole square and no more.
        let total = (1...12).map { Self.area(KundliGeometry.polygon(house: $0)) }.reduce(0, +)
        XCTAssertEqual(total, 1.0, accuracy: 0.0001, "the houses do not tile the chart")
    }

    func testKitesAndTrianglesHaveTheAreasTheyShould() {
        for house in [1, 4, 7, 10] {
            XCTAssertEqual(Self.area(KundliGeometry.polygon(house: house)), 0.125, accuracy: 0.0001)
        }
        for house in [2, 3, 5, 6, 8, 9, 11, 12] {
            XCTAssertEqual(Self.area(KundliGeometry.polygon(house: house)), 0.0625, accuracy: 0.0001)
        }
    }

    func testHouseOneIsAtTheTopAndSevenAtTheBottom() {
        // The one orientation rule a North Indian chart cannot get wrong.
        XCTAssertLessThan(KundliGeometry.labelAnchor(house: 1).y, 0.35)
        XCTAssertGreaterThan(KundliGeometry.labelAnchor(house: 7).y, 0.65)
        XCTAssertLessThan(KundliGeometry.labelAnchor(house: 4).x, 0.35)
        XCTAssertGreaterThan(KundliGeometry.labelAnchor(house: 10).x, 0.65)
    }

    func testEveryLabelAnchorSitsInsideItsOwnHouse() {
        for house in 1...12 {
            let anchor = KundliGeometry.labelAnchor(house: house)
            XCTAssertTrue(
                Self.contains(KundliGeometry.polygon(house: house), anchor),
                "house \(house)'s label would be drawn outside it"
            )
        }
    }

    /// The shoelace formula.
    private static func area(_ points: [CGPoint]) -> CGFloat {
        var sum: CGFloat = 0
        for i in points.indices {
            let a = points[i], b = points[(i + 1) % points.count]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }

    /// Winding test, which handles the concave kites the centroid test needs.
    private static func contains(_ polygon: [CGPoint], _ point: CGPoint) -> Bool {
        var inside = false
        var j = polygon.count - 1
        for i in polygon.indices {
            let a = polygon[i], b = polygon[j]
            if (a.y > point.y) != (b.y > point.y),
               point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}
