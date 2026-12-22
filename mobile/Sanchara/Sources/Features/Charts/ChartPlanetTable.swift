import SwiftUI

/// One of the main charts as the table and the house sheet describe it: which
/// chart, what is drawn, and what each planet is marked with. Built once per
/// chart by `MainChart.shown`, so the two never disagree.
struct ChartReading: Equatable {
    let id: ChartID
    /// The chart drawn: the birth chart, the Moon chart or a divisional one.
    let chart: NatalChart
    /// The divisional chart behind `chart`, when there is one.
    let varga: VargaChart?
    /// The birth chart: a divisional planet is described from where it sits in it.
    let birth: NatalChart
    let marks: [String: [ChartMark]]

    /// Houses are counted from the Moon.
    var fromMoon: Bool { id == .moon }

    /// Named in the house sheet's question, for a divisional chart only.
    var chartName: String? {
        guard case .varga = id else { return nil }
        return ChartCatalogue.entry(id).title
    }

    /// A planet's marks in words, without retrograde (the R beside its name says that).
    func words(_ planet: String) -> [String] {
        ChartPlanetTable.words(marks[planet] ?? [])
    }

    /// The line under a planet's name: its nakshatra, or for a divisional
    /// chart where it comes from, "From Aquarius 29°11', part 9 of 9". A
    /// divisional chart's planets carry their birth degree and nakshatra,
    /// which are not positions in that chart, so neither is shown bare.
    func detail(_ planet: ChartPlanet, script: NameScript) -> String? {
        guard let varga else { return planet.nakshatra }
        guard let from = birth.planet(named: planet.name),
              let part = varga.planets.first(where: { $0.name == planet.name })?.part else { return nil }
        return L10n.string("From \(Self.rashiName(from.sign, script)) \(from.degreeText), part \(part) of \(varga.parts)")
    }

    /// What VoiceOver reads for a planet: retrograde once, then the marks.
    func spoken(_ planet: ChartPlanet, script: NameScript) -> String {
        var parts: [String]
        if varga != nil {
            parts = [planet.name(in: script), Self.rashiName(planet.sign, script), L10n.string("House \(planet.house)")]
            if let detail = detail(planet, script: script) { parts.append(detail) }
            if planet.retrograde { parts.append(L10n.string("retrograde")) }
        } else {
            parts = [planet.spokenDescription]
        }
        return (parts + words(planet.name)).joined(separator: ", ")
    }

    static func rashiName(_ english: String, _ script: NameScript) -> String {
        Rashi(english: english)?.name(in: script) ?? english
    }
}

/// A house tapped on one chart. It carries that chart, so the sheet it opens
/// never changes meaning while it is open.
struct ChartHouse: Identifiable {
    let house: KundliHouse
    let reading: ChartReading
    var id: Int { house.number }
}

/// Everything the chart above encodes, in rows: the accessible path through it
/// and the one that survives the largest text sizes. It describes the chart the
/// switch is on, and it is where own sign and combust are written, in words,
/// since the diagram never draws them.
struct ChartPlanetTable: View {
    let reading: ChartReading
    let script: NameScript
    let onSelect: (KundliHouse) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TableBand(leading: L10n.string("Graha"), trailing: L10n.string("Sign · House"))

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(reading.chart.planets.enumerated()), id: \.element.id) { index, planet in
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

    private func row(_ planet: ChartPlanet) -> some View {
        Button {
            if let house = reading.chart.house(planet.house) { onSelect(house) }
        } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    // No room for two columns: the position goes under the name.
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 12) {
                                GlyphCircle(glyph: planet.glyph)
                                name(planet)
                                Spacer(minLength: 0)
                            }
                            about(planet)
                            position(planet, alignment: .leading)
                        }
                        chevron
                    }
                } else {
                    HStack(spacing: 12) {
                        GlyphCircle(glyph: planet.glyph)
                        VStack(alignment: .leading, spacing: 2) {
                            name(planet)
                            about(planet)
                        }
                        Spacer(minLength: 8)
                        position(planet, alignment: .trailing)
                        chevron
                    }
                }
            }
            .padding(.vertical, 10)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(reading.spoken(planet, script: script))
        .accessibilityHint(L10n.string("Opens house \(planet.house)"))
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.scaled(size: 12, weight: .semibold))
            .foregroundStyle(Theme.muted)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func name(_ planet: ChartPlanet) -> some View {
        let line = HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let mark = SkyBody(planet: planet.name) {
                SkyMark(mark, size: 18)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            }
            Text(planet.name(in: script) + (planet.retrograde ? " ℞" : ""))
                .font(.scaled(size: 15, weight: .semibold))
                .foregroundStyle(Theme.fg)
            if script != .english {
                Text(planet.name)
                    .font(.scaled(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        if typeSize.isAccessibilitySize {
            // Wrapping, never shrinking, so every name is the same size.
            line.fixedSize(horizontal: false, vertical: true)
        } else {
            line.lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    /// The nakshatra or "From …" line, then the marks in words, each on its own line.
    @ViewBuilder
    private func about(_ planet: ChartPlanet) -> some View {
        if let detail = reading.detail(planet, script: script) {
            Text(detail)
                .font(.brutMono(11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        let words = reading.words(planet.name)
        if !words.isEmpty {
            Text(words.joined(separator: ", "))
                .font(.brutMono(11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Sign and degree, then the house, as the table has always written them.
    private func position(_ planet: ChartPlanet, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(signText(planet))
                .font(.brutMono(12))
                .foregroundStyle(Theme.fg)
            Text(reading.fromMoon ? L10n.string("\(planet.house) from Moon") : L10n.string("House \(planet.house)"))
                .font(.brutMono(11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
    }

    /// The sign, with the degree where the degree is a position in this chart.
    /// Without a birth time the Moon's degree is a noon guess, so it is left off.
    private func signText(_ planet: ChartPlanet) -> String {
        let sign = ChartReading.rashiName(planet.sign, script)
        if reading.varga != nil || (planet.name == "Moon" && !reading.birth.isTimeKnown) { return sign }
        return "\(sign) \(planet.degreeText)"
    }

    /// The order a row writes its marks in. Retrograde is not among them: the
    /// R beside the name already says it.
    static let wordOrder: [ChartMark] = [.exalted, .debilitated, .own, .combust, .vargottama]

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
        case .combust: L10n.string("too close to the Sun")
        case .vargottama: L10n.string("same sign as the birth chart")
        case .retrograde, .moved: nil
        }
    }
}
