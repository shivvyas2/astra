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

    /// A table the screen can draw: one value for each of the twelve signs.
    /// A planet missing from the set, or a short or long array, is not.
    static func drawable(_ points: [Int]) -> Bool { points.count == 12 }

    /// The houses, counted from the Lagna, to mark as strongest and weakest.
    /// None when the table cannot be drawn, or when every house is equal
    /// and nothing stands out.
    static func marks(_ points: [Int], ascendant: Rashi) -> (strongest: Set<Int>, weakest: Set<Int>) {
        guard drawable(points), points.max() != points.min() else { return ([], []) }
        let found = extremes(points)
        let houses = { (signs: [Int]) in Set(signs.map { AshtakavargaWords.house(sign: $0, ascendant: ascendant) }) }
        return (houses(found.strongest), houses(found.weakest))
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

    /// "Strongest: 11th house (Sagittarius), 39 points." and the same for
    /// the weakest. A tie has a sentence of its own, "Strongest, tied: 3rd
    /// house (Aries) and 4th house (Taurus), 6 points.", so each language can
    /// agree in number, and names every tied house in house order, joined as
    /// the language joins a list. Each house carries its sign, named as the
    /// planet table names it, because the chart's numerals are signs. Nothing
    /// when the table cannot be drawn or every house is equal.
    static func sentences(_ points: [Int], ascendant: Rashi, script: NameScript) -> [String] {
        guard AshtakavargaTable.drawable(points) else { return [] }
        let found = AshtakavargaTable.extremes(points)
        guard let high = found.strongest.first, let low = found.weakest.first,
              points[high] != points[low] else { return [] }
        let strongest = named(found.strongest, ascendant, script)
        let weakest = named(found.weakest, ascendant, script)
        return [
            found.strongest.count > 1
                ? L10n.string("Strongest, tied: \(strongest), \(points[high]) points.")
                : L10n.string("Strongest: \(strongest), \(points[high]) points."),
            found.weakest.count > 1
                ? L10n.string("Weakest, tied: \(weakest), \(points[low]) points.")
                : L10n.string("Weakest: \(weakest), \(points[low]) points."),
        ]
    }

    /// What the numbers are out of.
    static func scale(_ table: AshtakavargaTable) -> String {
        switch table {
        case .sarva: L10n.string("Out of 337 across twelve houses; 28 is an average house.")
        case .planet: L10n.string("Out of 8 in each house; 4 or more counts as support.")
        }
    }

    /// Each house with its sign, "11th house (Sagittarius)", in house order,
    /// as one list. Houses are ordinals in English and plain numbers in
    /// Hindi and Gujarati, as `ChalitWords` writes them.
    private static func named(_ signs: [Int], _ ascendant: Rashi, _ script: NameScript) -> String {
        let formatter = ListFormatter()
        formatter.locale = L10n.locale
        let names = signs
            .map { (house: house(sign: $0, ascendant: ascendant), rashi: Rashi(rawValue: $0) ?? .mesha) }
            .sorted { $0.house < $1.house }
            .map { L10n.string("\(ChalitWords.house($0.house)) house (\($0.rashi.name(in: script)))") }
        return formatter.string(from: names) ?? names.joined(separator: ", ")
    }
}

/// Ashtakavarga: a chip for each of the eight tables, the chosen table's
/// points in the kundli's places with its strongest and weakest houses
/// washed in colour, and the same in words and aloud, so colour is never the
/// only signal.
struct AshtakavargaScreen: View {
    let chart: NatalChart
    let av: Ashtakavarga
    let script: NameScript
    /// The chosen table. The chart screen holds it, so its eyebrow follows the chip.
    @Binding var table: AshtakavargaTable
    /// The chips scroll sideways when they do not fit. Only pictures turn it
    /// off, since a picture cannot draw a scroll view.
    var chipsScroll = true
    /// The `MotionGate` key under which the points count up, once, the first
    /// time they are seen. Nil: they are simply there.
    var countsUpAs: String? = nil

    /// Not yet seen, and due to count up: the points wait at 0.
    @State private var waiting: Bool
    @State private var counting: Date?
    @State private var run: Task<Void, Never>?
    @Environment(\.pageIsShowing) private var pageIsShowing

    /// The count, then the washes on the strongest and weakest houses.
    static let countFor = 0.8
    static let washFor = 0.3

    init(chart: NatalChart, av: Ashtakavarga, script: NameScript, table: Binding<AshtakavargaTable>,
         chipsScroll: Bool = true, countsUpAs: String? = nil) {
        self.chart = chart
        self.av = av
        self.script = script
        _table = table
        self.chipsScroll = chipsScroll
        self.countsUpAs = countsUpAs
        _waiting = State(initialValue: countsUpAs.map { MotionGate.shouldPlay($0, .onceEver) } ?? false)
    }

    /// How far the count and the washes have come, `t` seconds in.
    static func counted(at t: Double) -> (counted: Double, washed: Double) {
        (Ink.easeOut(Ink.phase(t, 0, countFor)), Ink.easeInOut(Ink.phase(t, countFor, countFor + washFor)))
    }

    /// The table's Lagna, or the birth chart's if the table's is unreadable.
    private var ascendant: Rashi {
        Rashi(english: av.ascendant) ?? Rashi(english: chart.ascendant.sign) ?? .mesha
    }

    var body: some View {
        let points = table.points(in: av)
        let marks = AshtakavargaTable.marks(points, ascendant: ascendant)
        VStack(alignment: .leading, spacing: 16) {
            if chipsScroll {
                ScrollView(.horizontal, showsIndicators: false) { chipRow }
            } else {
                // As the scrolling row looks at rest: at its start, or at its
                // end once a chip in the second half has been scrolled to.
                let late = (AshtakavargaTable.all.firstIndex(of: table) ?? 0) >= AshtakavargaTable.all.count / 2
                // The hidden row only takes the width there is; the drawn
                // one keeps its full width and is cut at the edge.
                chipRow.hidden()
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: late ? .trailing : .leading) {
                        chipRow.fixedSize(horizontal: true, vertical: false)
                    }
                    .clipped()
            }
            Text(ChartCatalogue.entry(table.id).about)
                .font(.brutBody(13))
                .foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            // A table that is not twelve values says nothing rather than
            // drawing zeros where it has no numbers.
            if AshtakavargaTable.drawable(points) {
                Group {
                    if let counting {
                        // Only the numbers redraw each frame; the words below
                        // are built once.
                        SwiftUI.TimelineView(.animation) { frame in
                            let now = Self.counted(at: frame.date.timeIntervalSince(counting))
                            PointsChartView(ascendant: ascendant, points: points, counted: now.counted,
                                            strongest: marks.strongest, weakest: marks.weakest, marksHigh: false,
                                            washed: now.washed)
                        }
                    } else {
                        PointsChartView(ascendant: ascendant, points: points, counted: waiting ? 0 : 1,
                                        strongest: marks.strongest, weakest: marks.weakest, marksHigh: false,
                                        washed: waiting ? 0 : 1)
                    }
                }
                    .onFirstVisible(0.8) { if waiting { play() } }
                    .frame(maxWidth: 380)
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .brutCard()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Self.spoken(points, ascendant: ascendant, script: script,
                                                       strongest: marks.strongest, weakest: marks.weakest))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(AshtakavargaWords.sentences(points, ascendant: ascendant, script: script), id: \.self) { line in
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
        // Another table, or leaving: the count is done at once.
        .onChange(of: table) { finish() }
        .onChange(of: pageIsShowing) { _, showing in
            if !showing { finish() }
        }
        .onDisappear(perform: finish)
    }

    private func play() {
        guard let key = countsUpAs, !Theme.reducesMotion else { return finish() }
        MotionGate.recordPlayed(key, .onceEver)
        waiting = false
        counting = .now
        run = Task {
            try? await Task.sleep(for: .seconds(Self.countFor))
            guard !Task.isCancelled else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            try? await Task.sleep(for: .seconds(Self.washFor))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        run?.cancel()
        run = nil
        waiting = false
        counting = nil
    }

    /// One chip per table.
    private var chipRow: some View {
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
    /// points block reads, and "strongest" or "weakest" where the chart
    /// marks the house in colour.
    static func spoken(_ points: [Int], ascendant: Rashi, script: NameScript,
                       strongest: Set<Int>, weakest: Set<Int>) -> String {
        (1...12).map { house in
            let rashi = Rashi(rawValue: (ascendant.rawValue + house - 1) % 12) ?? ascendant
            let place = L10n.string("House \(house), \(rashi.name(in: script)), \(rashi.english)")
            let value = points.indices.contains(rashi.rawValue) ? points[rashi.rawValue] : 0
            if strongest.contains(house) { return "\(place): \(value), \(L10n.string("strongest"))" }
            if weakest.contains(house) { return "\(place): \(value), \(L10n.string("weakest"))" }
            return "\(place): \(value)"
        }
        .joined(separator: ". ")
    }
}
