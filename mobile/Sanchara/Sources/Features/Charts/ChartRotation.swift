import Foundation

extension NatalChart {
    /// The same chart turned to count its houses from `rashi`: that sign
    /// becomes house 1 and every planet's house is recounted from it. Positions
    /// are unchanged. With the Moon's sign this is the Chandra lagna.
    func counted(from rashi: Rashi) -> NatalChart {
        counted(from: rashi, degree: Self.degree(of: rashi, in: self))
    }

    /// The chart counted from the Sun, the Surya lagna.
    func suryaLagna() -> NatalChart {
        let sun = Rashi(english: sunSign) ?? ascendantRashi
        return counted(from: sun, degree: planet(named: "Sun")?.degree ?? 0)
    }

    /// The Moon's degree when counting from its sign, else the Sun's when
    /// counting from that, else 0.
    private static func degree(of rashi: Rashi, in chart: NatalChart) -> Double {
        if rashi.english == chart.moonSign { return chart.planet(named: "Moon")?.degree ?? 0 }
        if rashi.english == chart.sunSign { return chart.planet(named: "Sun")?.degree ?? 0 }
        return 0
    }

    func counted(from rashi: Rashi, degree: Double) -> NatalChart {
        let turned = planets.map { p in
            let r = Rashi(english: p.sign)?.rawValue ?? 0
            return ChartPlanet(
                name: p.name,
                sign: p.sign,
                degree: p.degree,
                house: (r - rashi.rawValue + 12) % 12 + 1,
                retrograde: p.retrograde,
                nakshatra: p.nakshatra
            )
        }
        return NatalChart(
            tradition: tradition,
            ascendant: Ascendant(sign: rashi.english, degree: degree),
            planets: turned,
            moonSign: moonSign,
            sunSign: sunSign,
            ayanamsa: ayanamsa,
            dasha: dasha,
            derived: nil,
            timeKnown: timeKnown,
            moonDay: moonDay
        )
    }
}

/// The three rings of a Sudarshan chart: the twelve houses counted from the
/// Lagna, from the Moon and from the Sun.
struct SudarshanRings: Sendable {
    let lagna: [KundliHouse]
    let moon: [KundliHouse]
    let sun: [KundliHouse]

    /// Nil without a birth time: the Lagna ring would be a guess.
    init?(chart: NatalChart) {
        guard chart.isTimeKnown else { return nil }
        lagna = chart.houses
        moon = chart.counted(from: Rashi(english: chart.moonSign) ?? chart.ascendantRashi).houses
        sun = chart.suryaLagna().houses
    }

    /// The same house number read in each ring, labelled by where it is
    /// counted from.
    func reading(house: Int) -> [(from: String, house: KundliHouse)] {
        let index = house - 1
        guard lagna.indices.contains(index) else { return [] }
        return [
            (L10n.string("Lagna"), lagna[index]),
            (L10n.string("Moon"), moon[index]),
            (L10n.string("Sun"), sun[index]),
        ]
    }
}
