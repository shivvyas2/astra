import SwiftUI

/// Everything the chart above encodes, in rows: the accessible path through it
/// and the one that survives the largest text sizes. It describes the chart the
/// switch is on, and it is where own sign and combust are written, in words,
/// since the diagram never draws them.
struct ChartPlanetTable: View {
    let id: ChartID
    /// The chart drawn above: the birth chart, the Moon chart or a divisional one.
    let shown: NatalChart
    /// The divisional chart behind `shown`, when there is one.
    let varga: VargaChart?
    /// The birth chart: a divisional row says where in it a planet comes from,
    /// and the Moon chart carries its marks.
    let birth: NatalChart
    let script: NameScript
    let onSelect: (KundliHouse) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TableBand(leading: L10n.string("Graha"), trailing: L10n.string("Sign · House"))

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(shown.planets.enumerated()), id: \.element.id) { index, planet in
                    if index > 0 {
                        BrutDivider()
                    }
                    row(planet)
                }
            }
            .padding(.horizontal, 4)
            .overlay(alignment: .bottom) { BrutDivider() }
        }
    }

    private var marks: [String: [ChartMark]] {
        if let varga { return ChartMarks.varga(varga) }
        return ChartMarks.birth(birth)
    }

    private var timeKnown: Bool { birth.isTimeKnown }

    private func row(_ planet: ChartPlanet) -> some View {
        let words = Self.words(marks[planet.name] ?? [])
        return Button {
            if let house = shown.house(planet.house) { onSelect(house) }
        } label: {
            HStack(spacing: 12) {
                GlyphCircle(glyph: planet.glyph)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(planet.name(in: script) + (planet.retrograde ? " ℞" : ""))
                            .font(.scaled(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                        if script != .english {
                            Text(planet.name)
                                .font(.scaled(size: 12, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    if let detail = detail(planet) {
                        Text(detail)
                            .font(.brutMono(11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    (Text(position(planet)).foregroundStyle(Theme.fg)
                        + Text(words.isEmpty ? "" : ", " + words.joined(separator: ", ")).foregroundStyle(Theme.muted))
                        .font(.brutMono(12))
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(houseText(planet))
                        .font(.brutMono(11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Image(systemName: "chevron.right")
                    .font(.scaled(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken(planet, words: words))
        .accessibilityHint(L10n.string("Opens house \(planet.house)"))
    }

    /// The sign, with the degree where the degree is a position in this chart.
    /// Without a birth time the Moon's degree is a noon guess, so it is left off.
    private func position(_ planet: ChartPlanet) -> String {
        if varga != nil || (planet.name == "Moon" && !timeKnown) { return rashiName(planet.sign) }
        return "\(rashiName(planet.sign)) \(planet.degreeText)"
    }

    private func houseText(_ planet: ChartPlanet) -> String {
        id == .moon ? L10n.string("\(planet.house) from Moon") : L10n.string("House \(planet.house)")
    }

    /// The nakshatra, or for a divisional chart where the planet comes from:
    /// "From Aquarius 29°12', part 9 of 9".
    private func detail(_ planet: ChartPlanet) -> String? {
        guard let varga else { return planet.nakshatra }
        guard let from = birth.planet(named: planet.name),
              let part = varga.planets.first(where: { $0.name == planet.name })?.part else { return nil }
        return L10n.string("From \(rashiName(from.sign)) \(from.degreeText), part \(part) of \(varga.parts)")
    }

    private func spoken(_ planet: ChartPlanet, words: [String]) -> String {
        var parts: [String]
        if varga != nil {
            parts = [planet.name(in: script), rashiName(planet.sign), houseText(planet)]
            if let detail = detail(planet) { parts.append(detail) }
            if planet.retrograde { parts.append(L10n.string("retrograde")) }
        } else {
            parts = [planet.spokenDescription]
        }
        // The spoken description already says retrograde.
        let retrograde = L10n.string("retrograde")
        parts += words.filter { $0 != retrograde }
        return parts.joined(separator: ", ")
    }

    private func rashiName(_ english: String) -> String {
        Rashi(english: english)?.name(in: script) ?? english
    }

    /// The order a row writes its marks in.
    static let wordOrder: [ChartMark] = [.exalted, .debilitated, .own, .retrograde, .combust, .vargottama]

    /// A planet's marks in words, lower-case, in the app's language.
    static func words(_ marks: [ChartMark]) -> [String] {
        wordOrder.filter(marks.contains).compactMap(\.word)
    }
}

private extension ChartMark {
    /// The mark as a word in a table row. Its own key, not `meaning` in lower
    /// case: lower-casing at runtime is wrong in Hindi and Gujarati.
    var word: String? {
        switch self {
        case .exalted: L10n.string("exalted")
        case .debilitated: L10n.string("debilitated")
        case .own: L10n.string("own sign")
        case .retrograde: L10n.string("retrograde")
        case .combust: L10n.string("too close to the Sun")
        case .vargottama: L10n.string("same sign as the birth chart")
        case .moved: nil
        }
    }
}
