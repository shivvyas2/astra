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

    /// What the planet table under the chart describes: the chart the switch
    /// is on, or the birth chart while that one is loading or out of reach.
    static func shown(_ selection: ChartID, chart: NatalChart, set: ChartSet?) -> (id: ChartID, chart: NatalChart, varga: VargaChart?) {
        let id = current(selection, options: options(chart: chart, set: set))
        guard let drawn = natal(for: id, chart: chart, set: set) else { return (.birth, chart, nil) }
        if case .varga(let code) = id { return (id, drawn, set?.varga(code)) }
        return (id, drawn, nil)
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

    /// Where the screen scrolls to bring the chart's first drawing into view.
    static let anchor = "rashi-chart"

    private var options: [ChartID] { MainChart.options(chart: chart, set: store.set) }
    private var current: ChartID { MainChart.current(selection, options: options) }
    private var showsSwitch: Bool { switchable && options.count > 1 }
    private var timeKnown: Bool { options.count > 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsSwitch {
                BrutSegmented(
                    options: options.map { ($0, ChartCatalogue.entry($0).title) },
                    selection: Binding(get: { current }, set: { selection = $0 })
                )
            } else {
                Text(timeKnown ? "Rashi chart" : "Chandra chart · houses from the Moon").eyebrow()
            }

            if drawn == nil, store.state == .offline {
                // A notice is its own card.
                chartArea
            } else {
                chartArea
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
            if case .varga(let code) = current, let varga = store.set?.varga(code) {
                Text("This chart's Lagna changes if your birth time is off by about \(max(1, varga.edgeMinutes)) minutes.")
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let drawn {
                ChartKey(
                    planets: drawn.planets.map(\.name),
                    hasRetrograde: drawn.planets.contains(where: \.retrograde),
                    fromMoon: !timeKnown,
                    script: script,
                    marks: Array(Set(marks.values.flatMap { $0 }))
                )
            }
        }
        .onChange(of: options) { _, offered in
            if !offered.contains(selection) { selection = MainChart.current(selection, options: offered) }
        }
    }

    private var drawn: NatalChart? { MainChart.natal(for: current, chart: chart, set: store.set) }
    private var marks: [String: [ChartMark]] { MainChart.marks(for: current, chart: chart, set: store.set) }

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
    private var chartArea: some View {
        let title = ChartCatalogue.entry(current).title
        if let drawn {
            // The birth chart draws itself the first time it is seen, and so
            // does the Moon chart when it is the only one.
            if current == .birth || !timeKnown {
                ZoomableChart(title: title) { fullScreen in
                    if fullScreen {
                        KundliChartView(chart: drawn, selected: $selectedHouse, script: script, marks: marks, showsDegrees: true)
                    } else {
                        KundliChartMoment(chart: drawn, selected: $selectedHouse, script: script, marks: marks)
                    }
                }
            } else {
                ZoomableChart(title: title) { fullScreen in
                    KundliChartView(
                        chart: drawn, selected: $selectedHouse, script: script, marks: marks,
                        // Navamsa's planets carry their birth degrees, which are
                        // not positions in this chart.
                        showsDegrees: fullScreen && current == .moon
                    )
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
