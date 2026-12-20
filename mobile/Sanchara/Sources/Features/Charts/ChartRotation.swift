import Foundation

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
            (L10n.string("From the Lagna"), lagna[index]),
            (L10n.string("From the Moon"), moon[index]),
            (L10n.string("From the Sun"), sun[index]),
        ]
    }
}
