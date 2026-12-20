import SwiftUI

/// What "Ask Astrya about this chart" carries to Ask. Nil for a chart the
/// chat cannot look up: a reading about it would have no facts behind it.
enum ChartQuestion {
    static func text(for id: ChartID) -> String? {
        switch id {
        case .birth: L10n.string("What stands out in my birth chart?")
        case .moon: L10n.string("What does my chart from the Moon show?")
        case .varga(let code): L10n.string("What does my \(code) \(ChartCatalogue.entry(id).title) chart show?")
        case .sarva, .bhinna: L10n.string("What does my Ashtakavarga show?")
        case .dasha: L10n.string("What is my dasha timeline telling me?")
        case .sun, .sudarshan, .chalit, .transit: nil
        }
    }
}

/// Bhava Chalit in words: which planets change house, and from where to where.
enum ChalitWords {
    /// "Mars moves from the 4th to the 5th."
    static func sentence(planet: String, from: Int, to: Int) -> String {
        L10n.string("\(planet) moves from the \(HouseDetailSheet.ordinal(from)) to the \(HouseDetailSheet.ordinal(to)).")
    }

    /// One sentence per planet that changes house, in the chart's order.
    static func sentences(_ chalit: Chalit, script: NameScript) -> [String] {
        chalit.planets.filter(\.moved).map {
            sentence(planet: ChartPlanet.name(english: $0.name, in: script), from: $0.rashiHouse, to: $0.house)
        }
    }
}

/// One chart from Explore more: its name, the chart, what it is for and how to
/// read it, its planets, and a way to ask about it. A divisional chart can
/// step to the one before or after it without leaving the screen.
struct ChartScreen: View {
    let id: ChartID
    let chart: NatalChart
    let store: ChartSetStore
    let script: NameScript

    /// The chart shown: `id`, or where previous and next have stepped to.
    @State private var current: ChartID
    @State private var selectedHouse: KundliHouse?
    @Environment(\.navigator) private var navigator
    @Environment(\.dismiss) private var dismiss

    init(id: ChartID, chart: NatalChart, store: ChartSetStore, script: NameScript) {
        self.id = id
        self.chart = chart
        self.store = store
        self.script = script
        _current = State(initialValue: id)
    }

    /// The divisional charts either side of `code`, nil at an end.
    static func steps(from code: String) -> (previous: String?, next: String?) {
        let codes = DivisionalListScreen.codes()
        guard let index = codes.firstIndex(of: code) else { return (nil, nil) }
        return (index > 0 ? codes[index - 1] : nil, index + 1 < codes.count ? codes[index + 1] : nil)
    }

    private var set: ChartSet? { store.set(for: chart) }
    private var entry: ChartEntry { ChartCatalogue.entry(current) }
    private var reading: ChartReading? { MainChart.reading(current, chart: chart, set: set) }

    var body: some View {
        ZStack {
            Atmosphere(mood: .dusk)
            ScrollView { page }
        }
        .clearsTabBar()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .houseSheet(selected: $selectedHouse, reading: reading, onAsk: houseAsk)
    }

    /// Everything under the bar. Not private, so a snapshot can render it
    /// without the scroll view around it.
    var page: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                // Bhava Chalit's classical name is its name: said once.
                if entry.traditional != entry.title { Text(entry.traditional).eyebrow() }
                Text(entry.title)
                    .brutHeading(32)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if case .varga(let code) = current { steps(code) }
            chartBody
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .readableColumn(480)
    }

    /// The body for each kind of chart. Ashtakavarga, Sudarshan and transits
    /// have screens of their own to come; until then they show their name and
    /// what they are for.
    @ViewBuilder
    private var chartBody: some View {
        switch current {
        case .birth, .moon, .sun, .varga, .chalit:
            diamond
        case .sarva, .bhinna, .sudarshan, .transit, .dasha:
            about
        }
    }

    private var about: some View {
        Text(entry.about)
            .font(.brutBody(15))
            .foregroundStyle(Theme.fg)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A chart drawn as a diamond, as the tab draws its own.
    @ViewBuilder
    private var diamond: some View {
        let reading = reading
        ChartPanel(
            id: current, reading: reading, state: store.state(for: chart),
            timeKnown: MainChart.timeKnown(chart: chart, set: set),
            script: script, selectedHouse: $selectedHouse, onAsk: houseAsk
        )
        if current == .chalit, let chalit = set?.chalit {
            let lines = ChalitWords.sentences(chalit, script: script)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines.isEmpty ? [L10n.string("No planet changes house.")] : lines, id: \.self) { line in
                    Text(line)
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        if let reading {
            ChartPlanetTable(reading: reading, script: script, onSelect: { selectedHouse = $0 })
            if let question = ChartQuestion.text(for: current) {
                SancharaPrimaryButton(title: L10n.string("Ask Astrya about this chart")) {
                    // As the house sheet does: close what is open, then go.
                    dismiss()
                    navigator.ask(question, false)
                }
                .accessibilityHint(L10n.string("Opens Ask with this question ready to send"))
            }
        }
    }

    /// A house's question, for the charts the chat can look up.
    private var houseAsk: ((String) -> Void)? {
        guard entry.canAsk else { return nil }
        let navigator = navigator
        return { question in navigator.ask(question, false) }
    }

    /// Previous and next through the divisional charts. At an end the button
    /// is not there.
    private func steps(_ code: String) -> some View {
        let steps = Self.steps(from: code)
        return HStack {
            if let previous = steps.previous {
                stepButton(previous, systemImage: "arrow.left", leading: true,
                           label: L10n.string("Previous chart, \(ChartCatalogue.entry(.varga(previous)).title)"))
            }
            Spacer(minLength: 8)
            if let next = steps.next {
                stepButton(next, systemImage: "arrow.right", leading: false,
                           label: L10n.string("Next chart, \(ChartCatalogue.entry(.varga(next)).title)"))
            }
        }
    }

    private func stepButton(_ code: String, systemImage: String, leading: Bool, label: String) -> some View {
        Button {
            selectedHouse = nil
            current = .varga(code)
        } label: {
            HStack(spacing: 8) {
                if leading { Image(systemName: systemImage).accessibilityHidden(true) }
                Text(code)
                if !leading { Image(systemName: systemImage).accessibilityHidden(true) }
            }
        }
        .buttonStyle(BrutButtonStyle(kind: .secondary, fullWidth: false))
        .accessibilityLabel(label)
    }
}
