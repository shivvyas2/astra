import Foundation

/// One person's charts as the server returns them: the birth chart, the
/// divisional charts, Ashtakavarga and Bhava Chalit. Property names match the
/// JSON keys because the API layer decodes with a plain `JSONDecoder`.
struct ChartSet: Codable, Equatable, Sendable {
    let version: Int
    let timeKnown: Bool
    let chart: NatalChart
    let vargas: [VargaChart]
    let ashtakavarga: Ashtakavarga?
    let chalit: Chalit?

    /// The only shape of set this build knows. A set with any other version
    /// is treated as no set: never drawn, never cached, never read back.
    static let supportedVersion = 1
    var isSupported: Bool { version == Self.supportedVersion }

    func varga(_ id: String) -> VargaChart? {
        vargas.first { $0.varga == id }
    }
}

struct VargaChart: Codable, Equatable, Sendable, Identifiable {
    let varga: String
    let ascendant: String
    let planets: [VargaPlanet]
    let edgeMinutes: Int
    let parts: Int

    var id: String { varga }

    /// A chart the existing renderer can draw: the varga's ascendant sign at
    /// degree 0, each planet in the varga's sign and house but with its birth
    /// degree and nakshatra (the table shows those as "from").
    func natal(from birth: NatalChart) -> NatalChart {
        let placed = planets.map { v -> ChartPlanet in
            let b = birth.planet(named: v.name)
            return ChartPlanet(
                name: v.name,
                sign: v.sign,
                degree: b?.degree ?? 0,
                house: v.house,
                retrograde: v.retrograde,
                nakshatra: b?.nakshatra
            )
        }
        return NatalChart(
            tradition: birth.tradition,
            ascendant: NatalChart.Ascendant(sign: ascendant, degree: 0),
            planets: placed,
            moonSign: birth.moonSign,
            sunSign: birth.sunSign,
            ayanamsa: birth.ayanamsa,
            dasha: birth.dasha,
            derived: nil,
            timeKnown: birth.timeKnown,
            moonDay: birth.moonDay
        )
    }
}

struct VargaPlanet: Codable, Equatable, Sendable {
    let name: String
    let sign: String
    let house: Int
    let retrograde: Bool
    let dignity: String?
    let vargottama: Bool
    let part: Int
}

struct Ashtakavarga: Codable, Equatable, Sendable {
    let bhinna: [String: [Int]]
    let sarva: [Int]
    let ascendant: String
}

struct Chalit: Codable, Equatable, Sendable {
    let houses: [ChalitHouse]
    let planets: [ChalitPlanet]

    /// The birth chart with only each planet's house replaced by its Chalit
    /// house. Ascendant, signs and degrees are unchanged.
    func natal(from birth: NatalChart) -> NatalChart {
        let placed = birth.planets.map { p -> ChartPlanet in
            guard let c = planets.first(where: { $0.name == p.name }) else { return p }
            return ChartPlanet(
                name: p.name,
                sign: p.sign,
                degree: p.degree,
                house: c.house,
                retrograde: p.retrograde,
                nakshatra: p.nakshatra
            )
        }
        return NatalChart(
            tradition: birth.tradition,
            ascendant: birth.ascendant,
            planets: placed,
            moonSign: birth.moonSign,
            sunSign: birth.sunSign,
            ayanamsa: birth.ayanamsa,
            dasha: birth.dasha,
            derived: birth.derived,
            timeKnown: birth.timeKnown,
            moonDay: birth.moonDay
        )
    }
}

struct ChalitHouse: Codable, Equatable, Sendable {
    let house: Int
    let start: Double
    let middle: Double
    let end: Double
}

struct ChalitPlanet: Codable, Equatable, Sendable {
    let name: String
    let house: Int
    let rashiHouse: Int
    let moved: Bool
}
