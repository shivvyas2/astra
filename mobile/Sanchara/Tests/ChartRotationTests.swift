import XCTest
@testable import Sanchara

final class ChartRotationTests: XCTestCase {

    private func planet(_ name: String, _ sign: String, house: Int, degree: Double = 10) -> ChartPlanet {
        ChartPlanet(name: name, sign: sign, degree: degree, house: house,
                    retrograde: false, nakshatra: nil)
    }

    /// Aries rising; Sun in Leo, Moon in Scorpio, Mars in Aries, Saturn in Pisces.
    private func chart(timeKnown: Bool? = nil) -> NatalChart {
        NatalChart(
            tradition: "vedic",
            ascendant: .init(sign: "Aries", degree: 3),
            planets: [
                planet("Sun", "Leo", house: 5, degree: 20),
                planet("Moon", "Scorpio", house: 8, degree: 7),
                planet("Mars", "Aries", house: 1),
                planet("Saturn", "Pisces", house: 12),
            ],
            moonSign: "Scorpio",
            sunSign: "Leo",
            ayanamsa: 24.17,
            dasha: nil,
            derived: nil,
            timeKnown: timeKnown
        )
    }

    func testSuryaLagnaPutsTheSunInTheFirstHouse() {
        let turned = chart().suryaLagna()
        XCTAssertEqual(turned.planet(named: "Sun")?.house, 1)
        XCTAssertEqual(turned.ascendant.sign, "Leo")
        for p in turned.planets {
            let r = Rashi(english: p.sign)!.rawValue
            XCTAssertEqual(p.house, (r - Rashi.simha.rawValue + 12) % 12 + 1, p.name)
        }
        XCTAssertEqual(turned.planet(named: "Mars")?.house, 9)
        XCTAssertEqual(turned.houses[0].rashi, .simha)
    }

    func testCountedFromMoonMatchesChandraLagna() {
        let c = chart()
        let a = c.counted(from: .vrishchika)
        let b = c.chandraLagna()
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.planet(named: "Moon")?.house, 1)
    }

    func testMoonAndSunInTheSameSignGiveTheSameHouses() {
        let shared = NatalChart(
            tradition: "vedic",
            ascendant: .init(sign: "Aries", degree: 3),
            planets: [
                planet("Sun", "Leo", house: 5, degree: 20),
                planet("Moon", "Leo", house: 5, degree: 7),
                planet("Mars", "Aries", house: 1),
            ],
            moonSign: "Leo",
            sunSign: "Leo",
            ayanamsa: 24.17,
            dasha: nil,
            derived: nil
        )
        let counted = shared.counted(from: .simha)
        XCTAssertEqual(counted.planets, shared.chandraLagna().planets)
        XCTAssertEqual(counted.planets, shared.suryaLagna().planets)
        XCTAssertEqual(counted.houses.map(\.rashi), shared.suryaLagna().houses.map(\.rashi))
        XCTAssertEqual(shared.chandraLagna().ascendant.degree, 7)
        XCTAssertEqual(shared.suryaLagna().ascendant.degree, 20)
    }

    func testCountedFromAnySign() {
        let turned = chart().counted(from: .meena)
        XCTAssertEqual(turned.planet(named: "Saturn")?.house, 1)
        XCTAssertEqual(turned.planet(named: "Mars")?.house, 2)
        XCTAssertEqual(turned.houses[0].rashi, .meena)
    }

    func testSudarshanNeedsABirthTime() {
        XCTAssertNil(SudarshanRings(chart: chart(timeKnown: false)))
        XCTAssertNotNil(SudarshanRings(chart: chart(timeKnown: true)))
        XCTAssertNotNil(SudarshanRings(chart: chart()))
    }

    func testSudarshanRings() throws {
        let rings = try XCTUnwrap(SudarshanRings(chart: chart()))
        XCTAssertEqual(rings.lagna[0].rashi, .mesha)
        XCTAssertEqual(rings.moon[0].rashi, .vrishchika)
        XCTAssertEqual(rings.sun[0].rashi, .simha)

        let reading = rings.reading(house: 1)
        XCTAssertEqual(reading.count, 3)
        XCTAssertEqual(reading.map(\.house.rashi), [.mesha, .vrishchika, .simha])
        XCTAssertEqual(reading.map(\.from), [L10n.string("From the Lagna"), L10n.string("From the Moon"), L10n.string("From the Sun")])
        XCTAssertEqual(rings.reading(house: 4).map(\.house.number), [4, 4, 4])
    }
}
