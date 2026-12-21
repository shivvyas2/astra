import SwiftUI
import XCTest
@testable import Sanchara

/// What the chart marks a planet with, and how each mark is drawn.
final class ChartMarksTests: XCTestCase {

    private func planet(_ name: String, house: Int = 1, retrograde: Bool = false) -> ChartPlanet {
        ChartPlanet(name: name, sign: "Aries", degree: 10, house: house, retrograde: retrograde, nakshatra: nil)
    }

    private func derived(_ name: String, dignity: String = "neutral", combust: Bool = false) -> DerivedPlanet {
        DerivedPlanet(name: name, house: 1, rules: [], dignity: dignity, combust: combust, fromSun: nil, aspects: [], conjunct: [])
    }

    private func chart(_ planets: [ChartPlanet], derived: [DerivedPlanet]?) -> NatalChart {
        NatalChart(
            tradition: "vedic",
            ascendant: .init(sign: "Aries", degree: 3),
            planets: planets,
            moonSign: "Aries",
            sunSign: "Aries",
            ayanamsa: 24.2,
            dasha: nil,
            derived: derived.map { DerivedFacts(planets: $0, houses: [], dasha: []) }
        )
    }

    // MARK: - From the data

    func testBirthMarksComeFromTheDerivedFactsAndTheRetrogradeFlag() {
        let marks = ChartMarks.birth(chart(
            [planet("Sun"), planet("Mercury"), planet("Saturn", retrograde: true), planet("Rahu", retrograde: true), planet("Moon")],
            derived: [
                derived("Sun", dignity: "exalted"),
                derived("Mercury", combust: true),
                derived("Saturn"),
                derived("Rahu"),
                derived("Moon", dignity: "debilitated"),
            ]
        ))
        XCTAssertEqual(marks["Sun"], [.exalted])
        XCTAssertEqual(marks["Mercury"], [.combust])
        XCTAssertEqual(marks["Saturn"], [.retrograde])
        XCTAssertEqual(marks["Moon"], [.debilitated])
        XCTAssertNil(marks["Rahu"], "the nodes are never marked retrograde")
    }

    func testABirthChartWithoutDerivedFactsStillMarksRetrogradePlanets() {
        let marks = ChartMarks.birth(chart([planet("Saturn", retrograde: true), planet("Sun")], derived: nil))
        XCTAssertEqual(marks, ["Saturn": [.retrograde]])
    }

    func testVargaMarksCarryVargottamaAndDignity() {
        let varga = VargaChart(
            varga: "D9", ascendant: "Aries",
            planets: [
                VargaPlanet(name: "Venus", sign: "Pisces", house: 12, retrograde: false, dignity: "exalted", vargottama: true, part: 9),
                VargaPlanet(name: "Mars", sign: "Aries", house: 1, retrograde: false, dignity: "own", vargottama: false, part: 1),
                VargaPlanet(name: "Moon", sign: "Taurus", house: 2, retrograde: false, dignity: nil, vargottama: false, part: 2),
                VargaPlanet(name: "Ketu", sign: "Libra", house: 7, retrograde: true, dignity: nil, vargottama: false, part: 7),
            ],
            edgeMinutes: 6, parts: 9
        )
        let marks = ChartMarks.varga(varga)
        XCTAssertEqual(Set(marks["Venus"] ?? []), [.exalted, .vargottama])
        XCTAssertEqual(marks["Mars"], [.own])
        XCTAssertNil(marks["Moon"])
        XCTAssertNil(marks["Ketu"])
    }

    func testChalitMarksOnlyThePlanetsThatMove() {
        let chalit = Chalit(houses: [], planets: [
            ChalitPlanet(name: "Sun", house: 2, rashiHouse: 1, moved: true),
            ChalitPlanet(name: "Moon", house: 4, rashiHouse: 4, moved: false),
        ])
        XCTAssertEqual(ChartMarks.chalit(chalit), ["Sun": [.moved]])
    }

    // MARK: - How each mark looks

    func testEachMarkHasItsSymbolTintAndPlace() {
        XCTAssertEqual(ChartMark.allCases.map(\.symbol), ["R", "↑", "↓", nil, nil, nil, "→"])
        XCTAssertEqual(ChartMark.allCases.filter(\.underlines), [.vargottama])
        XCTAssertEqual(ChartMark.allCases.filter { !$0.onChart }, [.own, .combust])
        XCTAssertEqual(ChartMark.allCases.filter { $0.tint == Theme.ember }, [.debilitated])
        XCTAssertTrue(ChartMark.allCases.filter { $0 != .debilitated }.allSatisfy { $0.tint == Theme.accent })
        XCTAssertEqual(ChartMark.allCases.map(\.meaningKey), [
            "Retrograde", "Exalted", "Debilitated", "In its own sign",
            "Same sign as the birth chart", "Too close to the Sun", "Changes house",
        ])
    }

    func testTheSuperscriptPutsTheArrowBeforeTheR() {
        let house = KundliHouse(number: 1, rashi: .mesha, planets: [planet("Saturn", retrograde: true), planet("Mercury")])
        let labels = KundliLabels(
            house, script: .english, side: 320, glyphSize: 15, typeSize: .large,
            marks: ["Saturn": [.retrograde, .exalted], "Mercury": [.own, .combust]]
        )
        XCTAssertEqual(labels.superscript(planet("Saturn", retrograde: true)), "↑R")
        XCTAssertEqual(labels.superscript(planet("Mercury")), "")
    }

    func testWithoutMarksTheSuperscriptIsTheRetrogradeFlagAsBefore() {
        let house = KundliHouse(number: 1, rashi: .mesha, planets: [planet("Saturn", retrograde: true), planet("Rahu", retrograde: true), planet("Sun")])
        let labels = KundliLabels(house, script: .english, side: 320, glyphSize: 15, typeSize: .large, marks: nil)
        XCTAssertEqual(labels.superscript(planet("Saturn", retrograde: true)), "R")
        XCTAssertEqual(labels.superscript(planet("Rahu", retrograde: true)), "R", "the chart as it ships draws the flag as given")
        XCTAssertEqual(labels.superscript(planet("Sun")), "")
    }

    func testAMarkedChartWithNothingMarkedStillKeepsTheNodesFreeOfR() {
        let saturn = planet("Saturn", retrograde: true), rahu = planet("Rahu", retrograde: true)
        let house = KundliHouse(number: 1, rashi: .mesha, planets: [saturn, rahu])
        let labels = KundliLabels(house, script: .english, side: 320, glyphSize: 15, typeSize: .large, marks: [:])
        XCTAssertEqual(labels.superscript(saturn), "R")
        XCTAssertEqual(labels.superscript(rahu), "")

        let spoken = KundliChartView.spoken(house, marks: [:], overlay: []).lowercased()
        XCTAssertEqual(spoken.components(separatedBy: "retrograde").count - 1, 1, "only Saturn is called retrograde, as drawn")
        let rahuSentence = try? XCTUnwrap(spoken.components(separatedBy: ". ").first { $0.hasPrefix("rahu") })
        XCTAssertFalse(rahuSentence?.contains("retrograde") ?? true)
    }

    func testTheDrawnSuperscriptWritesTheRInTheAppLanguage() {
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
        let saturn = planet("Saturn", retrograde: true)
        let labels = KundliLabels(
            KundliHouse(number: 1, rashi: .mesha, planets: [saturn]),
            script: .english, side: 320, glyphSize: 15, typeSize: .large, marks: ["Saturn": [.exalted]]
        )
        AppLanguage.shared.apply(code: "hi")
        XCTAssertEqual(labels.drawnSuperscript(saturn), "↑व")
        AppLanguage.shared.apply(code: "en")
        XCTAssertEqual(labels.drawnSuperscript(saturn), "↑R")
    }
}
