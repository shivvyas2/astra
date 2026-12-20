import SwiftUI

/// The three charts the Charts tab switches between, and what each draws.
enum MainChart {
    /// Birth, Moon and Navamsa; without a birth time only the Moon chart,
    /// which is then the main chart as it always was.
    static func options(timeKnown: Bool) -> [ChartID] {
        timeKnown ? ChartCatalogue.main : [.moon]
    }

    /// The selection if it is offered, else the first option, so a chart that
    /// stops being available never leaves the area empty.
    static func current(_ selection: ChartID, options: [ChartID]) -> ChartID {
        options.contains(selection) ? selection : (options.first ?? .moon)
    }

    /// The options for this chart and set: the set can say the time is unknown too.
    static func options(chart: NatalChart, set: ChartSet?) -> [ChartID] {
        options(timeKnown: chart.isTimeKnown && (set?.timeKnown ?? true))
    }

    /// The chart to draw, or nil when it needs the chart set and there is none.
    static func natal(for id: ChartID, chart: NatalChart, set: ChartSet?) -> NatalChart? {
        switch id {
        case .birth: chart
        case .moon: chart.chandraLagna()
        case .varga(let code): set?.varga(code)?.natal(from: chart)
        default: nil
        }
    }

    /// What each planet is marked with. The Moon chart carries the birth
    /// chart's marks: dignity, retrograde and closeness to the Sun do not
    /// change when houses are counted from the Moon.
    static func marks(for id: ChartID, chart: NatalChart, set: ChartSet?) -> [String: [ChartMark]] {
        switch id {
        case .birth, .moon: ChartMarks.birth(chart)
        case .varga(let code): set?.varga(code).map(ChartMarks.varga) ?? [:]
        default: [:]
        }
    }

    /// The chart the switch is on, as the planet table and the house sheet
    /// describe it. Nil while it needs the chart set and there is none: then
    /// nothing is described, rather than the birth chart under another name.
    static func shown(_ selection: ChartID, chart: NatalChart, set: ChartSet?) -> ChartReading? {
        let id = current(selection, options: options(chart: chart, set: set))
        guard let drawn = natal(for: id, chart: chart, set: set) else { return nil }
        var varga: VargaChart?
        if case .varga(let code) = id { varga = set?.varga(code) }
        return ChartReading(id: id, chart: drawn, varga: varga, birth: chart, marks: marks(for: id, chart: chart, set: set))
    }
}

/// The switch, the chart it is on, what that chart is for, and how to read it.
struct MainChartSection: View {
    let chart: NatalChart
    let store: ChartSetStore
    @Binding var selection: ChartID
    @Binding var selectedHouse: KundliHouse?
    let script: NameScript
    /// False where the selection cannot change (the kundli as a sheet): the
    /// switch is not shown and the chart reads as it always did.
    var switchable = true
    /// Carries a house's question to Ask, from the full-screen chart's own sheet.
    var onAsk: ((String) -> Void)? = nil

    /// Where the screen scrolls to bring the chart's first drawing into view.
    static let anchor = "rashi-chart"

    /// Only this chart's set: never the one before a birth time was corrected.
    private var set: ChartSet? { store.set(for: chart) }
    private var options: [ChartID] { MainChart.options(chart: chart, set: set) }
    private var current: ChartID { MainChart.current(selection, options: options) }
    private var showsSwitch: Bool { switchable && options.count > 1 }
    private var timeKnown: Bool { options.count > 1 }
    private var reading: ChartReading? { MainChart.shown(current, chart: chart, set: set) }

    var body: some View {
        let reading = reading
        VStack(alignment: .leading, spacing: 12) {
            if showsSwitch {
                BrutSegmented(
                    options: options.map { ($0, ChartCatalogue.entry($0).title) },
                    selection: Binding(get: { current }, set: { selection = $0 })
                )
            } else {
                Text(timeKnown ? "Rashi chart" : "Chandra chart · houses from the Moon").eyebrow()
            }

            if reading == nil, store.state == .offline {
                // A notice is its own card.
                chartArea(reading)
            } else {
                chartArea(reading)
                    .padding(14)
                    .brutCard()
                    .id(Self.anchor)
            }

            if showsSwitch {
                Text(ChartCatalogue.entry(current).about)
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let legend {
                // `charting-data.md › Designing effective charts`: "If you need to
                // create a chart that presents data in a novel way, help people
                // learn how to interpret the chart." Most people meeting a North
                // Indian kundli for the first time assume the numbers are houses.
                Text(legend)
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let varga = reading?.varga {
                Text("This chart's Lagna changes if your birth time is off by about \(max(1, varga.edgeMinutes)) minutes.")
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let reading {
                ChartKey(
                    planets: reading.chart.planets.map(\.name),
                    hasRetrograde: reading.chart.planets.contains(where: \.retrograde),
                    fromMoon: !timeKnown,
                    script: script,
                    marks: Array(Set(reading.marks.values.flatMap { $0 }))
                )
            }
        }
        .onChange(of: options) { _, offered in
            if !offered.contains(selection) { selection = MainChart.current(selection, options: offered) }
        }
    }

    /// How the houses are counted, for the two charts read from the birth chart.
    private var legend: LocalizedStringKey? {
        switch current {
        case .birth:
            "Houses sit in fixed places. The top diamond is always the first. The numeral in each is its rashi, counted from Mesha. Tap a house to see what it holds."
        case .moon:
            "The Moon's sign sits in the top diamond, and each house after it is counted from the Moon. The numeral in each is its rashi, counted from Mesha."
        default:
            nil
        }
    }

    @ViewBuilder
    private func chartArea(_ reading: ChartReading?) -> some View {
        let title = ChartCatalogue.entry(current).title
        if let reading {
            // Degrees in full screen only where they are positions in this
            // chart: not a divisional chart's (they are birth degrees), and not
            // without a birth time (the Moon's is a noon guess).
            let degrees = timeKnown && reading.varga == nil
            if current == .birth || !timeKnown {
                // The birth chart draws itself the first time it is seen, and
                // so does the Moon chart when it is the only one.
                ZoomableChart(title: title) { fullScreen in
                    if fullScreen {
                        FullScreenHouses(reading: reading, script: script, onAsk: onAsk, showsDegrees: degrees)
                    } else {
                        KundliChartMoment(chart: reading.chart, selected: $selectedHouse, script: script, marks: reading.marks)
                    }
                }
            } else {
                ZoomableChart(title: title) { fullScreen in
                    if fullScreen {
                        FullScreenHouses(reading: reading, script: script, onAsk: onAsk, showsDegrees: degrees)
                    } else {
                        KundliChartView(chart: reading.chart, selected: $selectedHouse, script: script, marks: reading.marks)
                    }
                }
            }
        } else if store.state == .offline {
            BrutNotice(text: L10n.string("Navamsa needs a connection the first time."), tone: .info)
        } else {
            ProgressView()
                .tint(Theme.muted)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .accessibilityLabel(L10n.string("Loading your chart"))
        }
    }
}

/// The full-screen chart. It is presented over the screen, which cannot then
/// present the house sheet, so it keeps its own selection and its own sheet.
private struct FullScreenHouses: View {
    let reading: ChartReading
    let script: NameScript
    let onAsk: ((String) -> Void)?
    let showsDegrees: Bool

    @State private var selected: KundliHouse?
    @State private var open: ChartHouse?
    /// Closes the full-screen chart itself.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        KundliChartView(chart: reading.chart, selected: $selected, script: script, marks: reading.marks, showsDegrees: showsDegrees)
            .onChange(of: selected?.number) { _, _ in
                if let selected { open = ChartHouse(house: selected, reading: reading) }
            }
            .sheet(item: $open, onDismiss: { selected = nil }) { tapped in
                HouseDetailSheet(house: tapped.house, onAsk: ask, reading: tapped.reading)
            }
    }

    /// Ask is behind the full-screen chart: close it, then go.
    private var ask: ((String) -> Void)? {
        guard let onAsk else { return nil }
        let dismiss = dismiss
        return { question in
            dismiss()
            onAsk(question)
        }
    }
}
