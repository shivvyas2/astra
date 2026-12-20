import SwiftUI

/// One of the eight Ashtakavarga tables: the total (Sarvashtakavarga), or the
/// points one planet gives each sign (Bhinnashtakavarga).
enum AshtakavargaTable: Hashable {
    case sarva, planet(String)

    /// The total, then the seven planets in their classical order.
    static let all: [AshtakavargaTable] = [.sarva] + ["Sun", "Moon", "Mars", "Mercury", "Jupiter", "Venus", "Saturn"].map { .planet($0) }

    /// The table a chart id opens on; nil for any other chart.
    init?(_ id: ChartID) {
        switch id {
        case .sarva: self = .sarva
        case .bhinna(let planet): self = .planet(planet)
        default: return nil
        }
    }

    /// The catalogue entry that says what this table is for.
    var id: ChartID {
        switch self {
        case .sarva: .sarva
        case .planet(let planet): .bhinna(planet)
        }
    }

    /// By sign, Aries first. Empty for a planet the set does not carry.
    func points(in av: Ashtakavarga) -> [Int] {
        switch self {
        case .sarva: av.sarva
        case .planet(let planet): av.bhinna[planet] ?? []
        }
    }

    /// What its chip says: "Total", or the planet in the chosen name script.
    func label(script: NameScript) -> String {
        switch self {
        case .sarva: L10n.string("Total")
        case .planet(let planet): ChartPlanet.name(english: planet, in: script)
        }
    }

    /// The signs holding the most and the fewest points. A tie returns every
    /// tied sign, in sign order.
    static func extremes(_ points: [Int]) -> (strongest: [Int], weakest: [Int]) {
        guard let most = points.max(), let fewest = points.min() else { return ([], []) }
        return (points.indices.filter { points[$0] == most }, points.indices.filter { points[$0] == fewest })
    }
}

/// An Ashtakavarga table in words: where it is strongest and weakest, and
/// what its numbers are out of.
enum AshtakavargaWords {
    /// The house a sign falls in, counted from the Lagna: 1 to 12.
    static func house(sign: Int, ascendant: Rashi) -> Int {
        (sign - ascendant.rawValue + 12) % 12 + 1
    }

    /// "Strongest: 11th house, 39 points." and "Weakest: 9th house, 20
    /// points." A tie names every tied house, in house order, joined as the
    /// language joins a list. Houses are ordinals in English and plain
    /// numbers in Hindi and Gujarati, as `ChalitWords` writes them.
    static func sentences(_ points: [Int], ascendant: Rashi) -> [String] {
        let found = AshtakavargaTable.extremes(points)
        guard let high = found.strongest.first, let low = found.weakest.first else { return [] }
        return [
            L10n.string("Strongest: \(houses(found.strongest, ascendant)) house, \(points[high]) points."),
            L10n.string("Weakest: \(houses(found.weakest, ascendant)) house, \(points[low]) points."),
        ]
    }

    /// What the numbers are out of.
    static func scale(_ table: AshtakavargaTable) -> String {
        switch table {
        case .sarva: L10n.string("Out of 337 across twelve houses; 28 is an average house.")
        case .planet: L10n.string("Out of 8 in each house; 4 is average.")
        }
    }

    private static func houses(_ signs: [Int], _ ascendant: Rashi) -> String {
        let formatter = ListFormatter()
        formatter.locale = L10n.locale
        let names = signs.map { house(sign: $0, ascendant: ascendant) }.sorted().map(ChalitWords.house)
        return formatter.string(from: names) ?? names.joined(separator: ", ")
    }
}

/// Ashtakavarga: a chip for each of the eight tables, the chosen table's
/// points in the kundli's places with its strongest and weakest houses
/// ringed, and the same in words, so colour is never the only signal.
struct AshtakavargaScreen: View {
    let chart: NatalChart
    let av: Ashtakavarga
    let script: NameScript

    @State private var table: AshtakavargaTable

    init(chart: NatalChart, av: Ashtakavarga, script: NameScript, table: AshtakavargaTable = .sarva) {
        self.chart = chart
        self.av = av
        self.script = script
        _table = State(initialValue: table)
    }

    /// The table's Lagna, or the birth chart's if the table's is unreadable.
    private var ascendant: Rashi {
        Rashi(english: av.ascendant) ?? Rashi(english: chart.ascendant.sign) ?? .mesha
    }

    var body: some View {
        let points = table.points(in: av)
        let found = AshtakavargaTable.extremes(points)
        let houses = { (signs: [Int]) in Set(signs.map { AshtakavargaWords.house(sign: $0, ascendant: ascendant) }) }
        VStack(alignment: .leading, spacing: 16) {
            chips
            Text(ChartCatalogue.entry(table.id).about)
                .font(.brutBody(13))
                .foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            PointsChartView(ascendant: ascendant, points: points,
                            ringed: houses(found.strongest), ringedWeak: houses(found.weakest))
                .frame(maxWidth: 380)
                .frame(maxWidth: .infinity)
                .padding(14)
                .brutCard()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(points))
            VStack(alignment: .leading, spacing: 6) {
                ForEach(AshtakavargaWords.sentences(points, ascendant: ascendant), id: \.self) { line in
                    Text(line)
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(AshtakavargaWords.scale(table))
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The chips in a row that scrolls when it does not fit.
    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) { chipRow }
    }

    /// One chip per table. Not private, so a snapshot can render the row
    /// without the scroll view around it.
    var chipRow: some View {
        HStack(spacing: 8) {
            ForEach(AshtakavargaTable.all, id: \.self) { option in
                BrutChip(text: option.label(script: script), active: table == option, color: Theme.accent) {
                    withAnimation(Theme.snap) { table = option }
                }
                .accessibilityAddTraits(table == option ? .isSelected : [])
            }
        }
    }

    /// Each house read aloud with its points, from the Lagna, as the chat's
    /// points block reads.
    private func spoken(_ points: [Int]) -> String {
        (1...12).map { house in
            let rashi = Rashi(rawValue: (ascendant.rawValue + house - 1) % 12) ?? ascendant
            let place = L10n.string("House \(house), \(rashi.name(in: script)), \(rashi.english)")
            let value = points.indices.contains(rashi.rawValue) ? points[rashi.rawValue] : 0
            return "\(place): \(value)"
        }
        .joined(separator: ". ")
    }
}
