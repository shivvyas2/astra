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
        options(timeKnown: timeKnown(chart: chart, set: set))
    }

    /// The birth time is known: the chart says so, and so does the set when there is one.
    static func timeKnown(chart: NatalChart, set: ChartSet?) -> Bool {
        chart.isTimeKnown && (set?.timeKnown ?? true)
    }

    /// The chart to draw, or nil when it needs the chart set and there is none.
    static func natal(for id: ChartID, chart: NatalChart, set: ChartSet?) -> NatalChart? {
        switch id {
        case .birth: chart
        case .moon: chart.chandraLagna()
        case .sun: chart.suryaLagna()
        case .varga(let code): set?.varga(code)?.natal(from: chart)
        case .chalit: set?.chalit?.natal(from: chart)
        default: nil
        }
    }

    /// What each planet is marked with. The Moon and Sun charts carry the
    /// birth chart's marks: dignity, retrograde and closeness to the Sun do
    /// not change when houses are counted from another planet.
    static func marks(for id: ChartID, chart: NatalChart, set: ChartSet?) -> [String: [ChartMark]] {
        switch id {
        case .birth, .moon, .sun: ChartMarks.birth(chart)
        case .varga(let code): set?.varga(code).map(ChartMarks.varga) ?? [:]
        case .chalit: set?.chalit.map(ChartMarks.chalit) ?? [:]
        default: [:]
        }
    }

    /// Whether anything on the screen needs the chart set: not without a
    /// birth time, when every chart that needs it is closed.
    static func needsSet(chart: NatalChart) -> Bool { chart.isTimeKnown }

    /// The chart the switch is on, as the planet table and the house sheet
    /// describe it. Nil while it needs the chart set and there is none: then
    /// nothing is described, rather than the birth chart under another name.
    static func shown(_ selection: ChartID, chart: NatalChart, set: ChartSet?) -> ChartReading? {
        reading(current(selection, options: options(chart: chart, set: set)), chart: chart, set: set)
    }

    /// Any one diamond chart as it is drawn and described, whether or not the
    /// switch offers it. Nil while it needs the chart set and there is none.
    static func reading(_ id: ChartID, chart: NatalChart, set: ChartSet?) -> ChartReading? {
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

    /// How many times the person has moved the switch: a new chart with no
    /// new switch is not theirs to watch travel.
    @State private var switches = 0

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
                    selection: Binding(get: { current }, set: {
                        switches += 1
                        selection = $0
                    })
                )
            } else {
                Text(timeKnown ? "Rashi chart" : "Chandra chart · houses from the Moon").eyebrow()
            }

            ChartPanel(
                id: current, reading: reading, state: store.state(for: chart), timeKnown: timeKnown,
                script: script, selectedHouse: $selectedHouse, onAsk: onAsk,
                showsAbout: showsSwitch,
                // The birth chart draws itself the first time it is seen, and
                // so does the Moon chart when it is the only one.
                drawsItself: current == .birth || !timeKnown,
                switches: switches
            )

            if switchable, let onAsk, reading != nil, let question = ChartQuestion.text(for: current) {
                ViewMoreRow(title: L10n.string("Ask Astrya about this chart")) { onAsk(question) }
                    .accessibilityHint(L10n.string("Opens Ask with this question ready to send"))
            }
        }
        .onChange(of: options) { _, offered in
            if !offered.contains(selection) { selection = MainChart.current(selection, options: offered) }
        }
    }
}

/// One diamond chart and what goes with it: the zoomable chart, what it is
/// for, how its houses are counted, how far the birth time may be off, and
/// the key. The Charts tab's switch and the chart screen both draw this, so a
/// chart reads the same wherever it is opened.
struct ChartPanel: View {
    let id: ChartID
    /// Nil while the chart needs the chart set and there is none.
    let reading: ChartReading?
    /// `ChartSetStore.state(for:)`: without a reading, `.loading` shows a
    /// spinner and anything else the connection notice.
    let state: ChartSetStore.State
    let timeKnown: Bool
    let script: NameScript
    @Binding var selectedHouse: KundliHouse?
    /// Carries a house's question to Ask, from the full-screen chart's own sheet.
    var onAsk: ((String) -> Void)? = nil
    var showsAbout = true
    /// The chart draws itself the first time it is seen.
    var drawsItself = false
    /// The key starts open. Only pictures use it.
    var keyStartsOpen = false
    /// The chart the planets travel from when this one first appears: on a
    /// chart screen, the birth chart, or the chart a step left. The Charts
    /// tab's switch needs none; its planets travel when the switch moves.
    var travelsFrom: ChartReading? = nil
    /// How long that first travel waits: a push's length, or nothing after a step.
    var travelDelay: Double = 0
    /// The switch's count of the person's own moves.
    var switches = 0

    /// The key's note that the Moon's sign is house 1 because the birth time
    /// is unknown: true only on the Moon chart, and only without a time.
    static func keyCountsFromMoon(_ reading: ChartReading, timeKnown: Bool) -> Bool {
        reading.fromMoon && !timeKnown
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if reading == nil, state != .loading {
                // A notice is its own card.
                chartArea
            } else {
                chartArea
                    .padding(14)
                    .brutCard()
                    .id(MainChartSection.anchor)
            }

            if showsAbout {
                Text(ChartCatalogue.entry(id).about)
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
                    fromMoon: Self.keyCountsFromMoon(reading, timeKnown: timeKnown),
                    script: script,
                    marks: Array(Set(reading.marks.values.flatMap { $0 })),
                    open: keyStartsOpen
                )
            }
        }
    }

    /// How the houses are counted, for the two charts read from the birth chart.
    private var legend: LocalizedStringKey? {
        switch id {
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
        let title = ChartCatalogue.entry(id).title
        if let reading {
            // Degrees in full screen only where they are positions in this
            // chart: not a divisional chart's (they are birth degrees), and not
            // without a birth time (the Moon's is a noon guess).
            let degrees = timeKnown && reading.varga == nil
            // One chart area for every chart, so its travel outlives a switch
            // between the chart that draws itself and the rest. A new chart
            // starts unzoomed.
            ZoomableChart(title: title, resetsOn: id) { fullScreen in
                if fullScreen {
                    FullScreenHouses(reading: reading, script: script, onAsk: onAsk, showsDegrees: degrees)
                } else {
                    ChartTravelHost(
                        target: ChartStop(reading: reading, drawsItself: drawsItself),
                        from: travelsFrom.map { ChartStop(reading: $0, drawsItself: $0.id == .birth) },
                        appearDelay: travelDelay,
                        switches: switches,
                        // Not over a chart about to draw itself for the first time.
                        enabled: !(drawsItself && MotionGate.shouldPlay(KundliReveal.key(for: reading.chart), .onceEver)),
                        script: script
                    ) {
                        if drawsItself {
                            KundliChartMoment(chart: reading.chart, selected: $selectedHouse, script: script, marks: reading.marks)
                        } else {
                            KundliChartView(chart: reading.chart, selected: $selectedHouse, script: script, marks: reading.marks)
                        }
                    }
                }
            }
        } else if state != .loading {
            BrutNotice(
                text: id == .varga("D9")
                    ? L10n.string("Navamsa needs a connection the first time.")
                    : L10n.string("This chart needs a connection the first time."),
                tone: .info
            )
        } else {
            ProgressView()
                .tint(Theme.muted)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .accessibilityLabel(L10n.string("Loading your chart"))
        }
    }
}

/// Opens the house sheet for a house picked on `reading`'s chart. The chart
/// is captured when the house is picked, so the sheet keeps its meaning even
/// if the chart behind it changes while it is open.
struct HouseSheetHost: ViewModifier {
    @Binding var selected: KundliHouse?
    let reading: ChartReading?
    let onAsk: ((String) -> Void)?
    var closesItselfOnAsk = true

    @State private var open: ChartHouse?

    func body(content: Content) -> some View {
        content
            .onChange(of: selected?.number) { _, _ in
                if let selected, let reading { open = ChartHouse(house: selected, reading: reading) }
            }
            .sheet(item: $open, onDismiss: { selected = nil }) { tapped in
                HouseDetailSheet(house: tapped.house, onAsk: onAsk, reading: tapped.reading, closesItselfOnAsk: closesItselfOnAsk)
            }
    }
}

extension View {
    func houseSheet(selected: Binding<KundliHouse?>, reading: ChartReading?, onAsk: ((String) -> Void)?, closesItselfOnAsk: Bool = true) -> some View {
        modifier(HouseSheetHost(selected: selected, reading: reading, onAsk: onAsk, closesItselfOnAsk: closesItselfOnAsk))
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
    /// Closes the full-screen chart itself.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        KundliChartView(chart: reading.chart, selected: $selected, script: script, marks: reading.marks, showsDegrees: showsDegrees)
            // The sheet does not close itself on Ask: closing the cover takes
            // the sheet down with it, one dismissal rather than two.
            .houseSheet(selected: $selected, reading: reading, onAsk: ask, closesItselfOnAsk: false)
    }

    /// Ask is behind the full-screen chart: close it (and the sheet on it), then go.
    private var ask: ((String) -> Void)? {
        guard let onAsk else { return nil }
        let dismiss = dismiss
        return { question in
            dismiss()
            onAsk(question)
        }
    }
}
