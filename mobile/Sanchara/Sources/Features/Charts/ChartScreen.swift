import SwiftUI

/// What "Ask Astrya about this chart" carries to Ask. Nil for a chart the
/// chat cannot look up: a reading about it would have no facts behind it.
enum ChartQuestion {
    static func text(for id: ChartID) -> String? {
        switch id {
        case .birth: L10n.string("What stands out in my birth chart?")
        case .moon: L10n.string("What does my chart from the Moon show?")
        case .varga(let code): L10n.string("What does my \(code) \(ChartCatalogue.entry(id).title) chart show?")
        case .sarva: L10n.string("What does my Ashtakavarga show?")
        case .bhinna(let planet):
            L10n.string("What do my Ashtakavarga points for \(ChartPlanet.name(english: planet, in: .followingLanguage)) show?")
        case .dasha: L10n.string("What is my dasha timeline telling me?")
        case .sun, .sudarshan, .chalit, .transit: nil
        }
    }
}

/// Bhava Chalit in words: which planets change house, and from where to where.
enum ChalitWords {
    /// "Mars moves from the 4th to the 5th."
    ///
    /// The houses arrive as ordinals in English and as plain numbers in every
    /// other language: Hindi and Gujarati put a case ending after them ("भाव 4
    /// से"), which a formatted ordinal cannot take.
    static func sentence(planet: String, from: Int, to: Int) -> String {
        L10n.string("\(planet) moves from the \(house(from)) to the \(house(to)).")
    }

    /// A house number as these sentences write it. Ashtakavarga's words use it too.
    static func house(_ number: Int) -> String {
        L10n.locale.language.languageCode == .english ? HouseDetailSheet.ordinal(number) : String(number)
    }

    /// One sentence per planet that changes house, in the chart's order.
    static func sentences(_ chalit: Chalit, script: NameScript) -> [String] {
        chalit.planets.filter(\.moved).map {
            sentence(planet: ChartPlanet.name(english: $0.name, in: script), from: $0.rashiHouse, to: $0.house)
        }
    }
}

/// When a view in Explore more starts a chart set fetch: only when the chart
/// needs the set, the birth time is known, and nothing has been tried
/// (`.idle`). Never while one runs, and never after a failure, which would
/// retry in a loop; Try again and a tap on an offline row are the retries.
enum ChartLoad {
    static func shouldStart(needsSet: Bool, timeKnown: Bool, state: ChartSetStore.State) -> Bool {
        needsSet && timeKnown && state == .idle
    }
}

/// One chart from Explore more: its name, the chart, what it is for and how to
/// read it, its planets, and a way to ask about it. A divisional chart can
/// step to the one before or after it without leaving the screen. A chart
/// that cannot be drawn says why, as its row in Explore more does.
struct ChartScreen: View {
    let id: ChartID
    let chart: NatalChart
    let store: ChartSetStore
    let script: NameScript
    /// Opens the birth details with the time picker, as Explore more does.
    var onAddBirthTime: () -> Void = {}
    /// Pops back to the Charts tab: Ask leaves nothing of Explore more behind.
    var onClose: () -> Void = {}
    /// The key starts open. Only pictures use it.
    var keyStartsOpen = false
    /// Ashtakavarga's chips sit in a row that scrolls. Only pictures turn it
    /// off, since a picture cannot draw a scroll view.
    var chipsScroll = true
    /// The transit screen's model. Only pictures pass one in.
    var transit: TransitModel? = nil

    /// The chart shown: `id`, or where previous and next have stepped to.
    @State private var current: ChartID
    /// The divisional chart a step left, which the planets travel from. Nil
    /// until a step: then they travel from the birth chart.
    @State private var left: ChartID?
    @State private var selectedHouse: KundliHouse?
    /// The spoke picked on the Sudarshan Chakra, which opens its own sheet.
    @State private var sudarshanHouse: Int?
    /// The Ashtakavarga table its chips have chosen; the eyebrow follows it.
    @State private var table: AshtakavargaTable
    @Environment(\.navigator) private var navigator
    @Environment(\.dismiss) private var dismiss

    init(id: ChartID, chart: NatalChart, store: ChartSetStore, script: NameScript,
         onAddBirthTime: @escaping () -> Void = {}, onClose: @escaping () -> Void = {},
         keyStartsOpen: Bool = false, table: AshtakavargaTable? = nil, chipsScroll: Bool = true,
         transit: TransitModel? = nil) {
        self.id = id
        self.chart = chart
        self.store = store
        self.script = script
        self.onAddBirthTime = onAddBirthTime
        self.onClose = onClose
        self.keyStartsOpen = keyStartsOpen
        self.chipsScroll = chipsScroll
        self.transit = transit
        _current = State(initialValue: id)
        _table = State(initialValue: table ?? AshtakavargaTable(id) ?? .sarva)
    }

    /// What the screen shows in place of the chart, or the chart itself.
    enum Content: Equatable { case chart, needsBirthTime, loading, needsConnection, withheld }

    /// `state` is `ChartSetStore.state(for:)`. Nothing tried yet (`.idle`) or
    /// a fetch running is loading, since the screen starts a fetch itself;
    /// only a fetch that failed asks for a connection. Explore more's rows
    /// use the same rule, so a row and its screen never disagree.
    static func content(_ id: ChartID, timeKnown: Bool, hasSet: Bool, state: ChartSetStore.State) -> Content {
        switch ChartCatalogue.availability(id, timeKnown: timeKnown, hasSet: hasSet) {
        case .open: .chart
        case .withheld: .withheld
        case .needsBirthTime: .needsBirthTime
        case .needsConnection: state == .offline ? .needsConnection : .loading
        }
    }

    /// The small line over the title: the classical name, unless it is the
    /// chart's name already (Bhava Chalit), compared by key so the answer is
    /// the same in every language.
    static func eyebrow(_ id: ChartID) -> String? {
        let entry = ChartCatalogue.entry(id)
        return entry.titleKey == entry.traditional ? nil : entry.traditional
    }

    /// The chart the header describes: on Ashtakavarga, the table its chips
    /// have chosen, so the eyebrow says Bhinnashtakavarga for one planet.
    static func headerID(_ current: ChartID, table: AshtakavargaTable) -> ChartID {
        AshtakavargaTable(current) == nil ? current : table.id
    }

    /// How long the planets wait before they set off: the push's length when
    /// the screen has just been opened from the birth chart, nothing after a
    /// step, when the chart being left is the one on screen.
    static func travelDelay(left: ChartID?) -> Double {
        left == nil ? ChartTravel.appearDelay : 0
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
    private var timeKnown: Bool { MainChart.timeKnown(chart: chart, set: set) }
    private var content: Content {
        Self.content(current, timeKnown: timeKnown, hasSet: set != nil, state: store.state(for: chart))
    }

    var body: some View {
        ZStack {
            Atmosphere(mood: .dusk)
            ScrollView { page }
        }
        .clearsTabBar()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        // Ask pops this screen, which takes the sheet down with it.
        .houseSheet(selected: $selectedHouse, reading: reading, onAsk: houseAsk, closesItselfOnAsk: false)
        // When the screen appears, steps, or its chart changes: fetch the set
        // this chart needs if nothing has been tried. Keyed by the chart and
        // the step, which a load cannot change; the load runs outside this
        // view's task, so stepping or leaving never cancels it. After a
        // failure, Try again is the retry.
        .task(id: "\(KundliReveal.key(for: chart))|\(current)") {
            if ChartLoad.shouldStart(needsSet: ChartCatalogue.needsSet(current), timeKnown: timeKnown,
                                     state: store.state(for: chart)) {
                Task { await store.load(for: chart) }
            }
        }
        .onChange(of: content == .withheld, initial: true) { _, withheld in
            if withheld { dismiss() }
        }
    }

    /// Everything under the bar. Not private, so a snapshot can render it
    /// without the scroll view around it.
    var page: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                if let eyebrow = Self.eyebrow(Self.headerID(current, table: table)) {
                    // As `ScreenHeader` draws its eyebrow.
                    Text(eyebrow)
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                Text(entry.title)
                    .brutHeading(32)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if case .varga(let code) = current { steps(code) }
            VStack(alignment: .leading, spacing: 24) { chartBody }
                // A new chart starts unzoomed, with its key closed.
                .id(current)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .readableColumn(480)
    }

    /// The body for each kind of chart. The dasha timeline has a screen of
    /// its own to come; until then it shows its name and what it is for.
    @ViewBuilder
    private var chartBody: some View {
        let content = content
        switch content {
        case .withheld:
            EmptyView()
        case .needsBirthTime:
            needsTime
        case .chart, .loading, .needsConnection:
            switch current {
            case .birth, .moon, .sun, .varga, .chalit:
                diamond(content)
            case .sarva, .bhinna:
                ashtakavarga(content)
            case .sudarshan:
                sudarshan(content)
            case .transit:
                // Its own fetch, not the chart set's; a new chart starts afresh.
                TransitScreen(chart: chart, script: script, model: transit, keyStartsOpen: keyStartsOpen,
                              onAsk: ask)
                    .id(KundliReveal.key(for: chart))
            case .dasha:
                about
            }
        }
    }

    private var about: some View {
        Text(entry.about)
            .font(.brutBody(15))
            .foregroundStyle(Theme.fg)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The chart needs a birth time: what it is for, why it is missing, and the fix.
    private var needsTime: some View {
        VStack(alignment: .leading, spacing: 16) {
            about
            Text("Needs your birth time")
                .font(.brutBody(13))
                .foregroundStyle(Theme.muted)
            SancharaPrimaryButton(title: L10n.string("Add birth time"), kind: .accent, action: onAddBirthTime)
                .accessibilityHint("Opens your birth details with the time picker")
        }
    }

    /// A chart drawn as a diamond, as the tab draws its own; or, while its
    /// set is missing, the spinner or the connection notice in its place.
    @ViewBuilder
    private func diamond(_ content: Content) -> some View {
        let reading = content == .chart ? reading : nil
        ChartPanel(
            id: current, reading: reading, state: content == .loading ? .loading : (content == .needsConnection ? .offline : .ready),
            timeKnown: timeKnown,
            script: script, selectedHouse: $selectedHouse, onAsk: houseAsk,
            keyStartsOpen: keyStartsOpen,
            travelsFrom: MainChart.reading(left ?? .birth, chart: chart, set: set),
            travelDelay: Self.travelDelay(left: left)
        )
        if content == .needsConnection {
            SancharaSecondaryButton(title: L10n.string("Try again")) {
                Task { await store.load(for: chart) }
            }
        }
        if current == .chalit, reading != nil, let chalit = set?.chalit {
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
            askButton
        }
    }

    /// Ashtakavarga's tables once the set is here; until then the spinner or
    /// the connection notice, as a diamond chart shows them.
    @ViewBuilder
    private func ashtakavarga(_ content: Content) -> some View {
        if content != .chart {
            diamond(content)
        } else if let av = set?.ashtakavarga {
            AshtakavargaScreen(chart: chart, av: av, script: script, table: $table, chipsScroll: chipsScroll,
                               countsUpAs: ChartTravel.ashtakavargaKey(for: chart))
            askButton
        } else {
            about
        }
    }

    /// The three rings, drawn on the phone from the birth chart; it needs no
    /// chart set. Without a birth time the screen has already said why it is
    /// missing, so the rings are only built for a chart with a time.
    @ViewBuilder
    private func sudarshan(_ content: Content) -> some View {
        if content == .chart, let rings = SudarshanRings(chart: chart) {
            SudarshanView(rings: rings, selectedHouse: $sudarshanHouse, script: script,
                          drawsItselfAs: ChartTravel.sudarshanKey(for: chart))
            Text(entry.about)
                .font(.brutBody(13))
                .foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            ChartKey(planets: chart.planets.map(\.name), hasRetrograde: false, script: script,
                     marks: [], wheel: true, open: keyStartsOpen)
            askButton
        } else {
            about
        }
    }

    /// "Ask Astrya about this chart", for the charts the chat can look up.
    @ViewBuilder
    private var askButton: some View {
        if let question = ChartQuestion.text(for: Self.headerID(current, table: table)) {
            SancharaPrimaryButton(title: L10n.string("Ask Astrya about this chart")) {
                ask(question)
            }
            .accessibilityHint(L10n.string("Opens Ask with this question ready to send"))
        }
    }

    /// Back to the Charts tab, then into Ask: the same from the button, the
    /// house sheet and the full-screen chart.
    private func ask(_ question: String) {
        onClose()
        navigator.ask(question, false)
    }

    /// A house's question, for the charts the chat can look up.
    private var houseAsk: ((String) -> Void)? {
        guard entry.canAsk else { return nil }
        let onClose = onClose
        let navigator = navigator
        return { question in
            onClose()
            navigator.ask(question, false)
        }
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
            left = current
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
