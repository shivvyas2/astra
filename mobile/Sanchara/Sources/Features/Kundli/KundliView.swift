import SwiftUI

/// The kundli screen.
///
/// The job of this screen is narrow and worth stating: help someone find where
/// a planet sits and what a house holds. It does not interpret — that is what
/// the reading is for — so nothing here is generated, and every number on it
/// comes from the ephemeris.
///
/// Two rules shaped the layout. First, `charting-data.md › Best practices`:
/// "Keep a chart simple, letting people choose when they want additional
/// details" — so the diagram shows glyphs and rashi numerals only, and degrees,
/// nakshatras and retrogrades live in the table below and in the house sheet.
/// Second, `charts.md › Best practices`: "don't require interaction to reveal
/// critical information" — so the table under the chart repeats everything the
/// diagram encodes, in plain rows that take unbounded Dynamic Type.
struct KundliView: View {
    let details: BirthProfileDetails
    let chart: NatalChart
    /// True when this view is a tab rather than a sheet: no Done button, no
    /// inline title, and a `ScreenHeader` opening the scroll content instead.
    var embedded = false
    /// The chart set behind the Moon and Navamsa charts and the table under them.
    let store: ChartSetStore
    /// Which of the main charts is shown. Owned by the tab so it survives
    /// leaving the tab and coming back.
    @Binding var selection: ChartID

    @Environment(\.dismiss) private var dismiss
    /// The house picked on the chart or in the table; it opens the house sheet.
    @State private var selectedHouse: KundliHouse?
    @State private var share: SharePayload?
    @State private var isPreparingPDF = false
    @State private var errorMessage: String?
    @State private var showPeriods = false
    @State private var showAddTime = false
    /// What Explore more has pushed. Kept here rather than in the section,
    /// which moves column when the iPad's layout changes; clearing it pops
    /// back to the tab.
    @State private var explored: ChartCatalogue.ExploreRow?
    @Environment(\.navigator) private var navigator
    /// Sanskrit, Hindi, Gujarati or English names for grahas and rashis.
    @AppStorage(NameScript.storageKey) private var chosenNames: NameScript?
    private var script: NameScript { chosenNames ?? .followingLanguage }

    var body: some View {
        NavigationStack {
            ZStack {
                Atmosphere(mood: .dusk)
                ScrollViewReader { proxy in
                ScrollView {
                    if wide {
                        // iPad: the chart and its reading side by side, so
                        // the diagram stays in view while the table is read.
                        HStack(alignment: .top, spacing: 40) {
                            VStack(alignment: .leading, spacing: 28) {
                                chartColumn
                            }
                            .frame(maxWidth: 480)
                            VStack(alignment: .leading, spacing: 28) {
                                detailColumn
                            }
                            .frame(maxWidth: 480)
                        }
                        .padding(.horizontal, 32)
                        .padding(.vertical, 28)
                        .readableColumn(1080)
                    } else {
                        VStack(alignment: .leading, spacing: 28) {
                            chartColumn
                            detailColumn
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                        .readableColumn(480)
                    }
                }
                .task(id: pageIsShowing) { await bringInTheReveal(proxy) }
                .navigationDestination(item: $explored) { row in
                    switch row {
                    case .divisional:
                        DivisionalListScreen(chart: chart, store: store, script: script,
                                             onAddBirthTime: { showAddTime = true }, onClose: { explored = nil })
                    case .chart(let id):
                        ChartScreen(id: id, chart: chart, store: store, script: script,
                                    onAddBirthTime: { showAddTime = true }, onClose: { explored = nil })
                    }
                }
                }
            }
            .clearsTabBar(active: embedded)
            .navigationTitle(embedded ? "" : L10n.string("Your kundli"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if embedded {
                        ProfileAvatarButton()
                    } else {
                        Button("Done") { dismiss() }
                            .font(.scaled(size: 14, weight: .bold))
                            .foregroundStyle(Theme.fg)
                    }
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
        .presentationBackground(Theme.bg)
        // The chart is captured when a house is picked, so the sheet keeps its
        // meaning even if the switch's chart set arrives while it is open.
        .houseSheet(selected: $selectedHouse, reading: shown, onAsk: askFromHouse)
        // Every tab stays mounted, so the tab's first load runs once at launch.
        // Try again when the page is shown, or a chart that needs the set is
        // picked, while this chart's set is missing.
        .onChange(of: pageIsShowing) { _, showing in
            if showing { retryChartSet() }
        }
        .onChange(of: selection) { _, picked in
            if case .varga = picked { retryChartSet() }
        }
        .sheet(isPresented: $showPeriods) {
            PeriodExplainerView()
        }
        .sheet(isPresented: $showAddTime) {
            // Saving posts `.birthDetailsSaved`; the ProfileStore behind this
            // screen reloads and hands down the recomputed chart.
            IntakeView(initial: details, addingBirthTime: true, onCancel: { showAddTime = false }) {
                showAddTime = false
            }
        }
        .sheet(item: $share) { payload in
            ShareSheet(items: [payload.url])
        }
    }

    @Environment(\.pageIsShowing) private var pageIsShowing

    private func retryChartSet() {
        guard embedded, MainChart.needsSet(chart: chart), store.set(for: chart) == nil else { return }
        Task { await store.load(for: chart) }
    }

    /// The first time a chart is seen it draws itself, and on a phone it
    /// starts below the fold: bring it up, once. Never after that.
    private func bringInTheReveal(_ proxy: ScrollViewProxy) async {
        // Only the chart that draws itself is worth scrolling to.
        guard shown?.id == .birth || !chart.isTimeKnown else { return }
        let key = KundliReveal.key(for: drawnChart)
        guard pageIsShowing, !wide, MotionGate.shouldPlay(key, .onceEver) else { return }
        try? await Task.sleep(for: .seconds(0.9))
        guard !Task.isCancelled, MotionGate.shouldPlay(key, .onceEver) else { return }
        withAnimation(Theme.motion(.easeInOut(duration: 0.8))) {
            proxy.scrollTo(MainChartSection.anchor, anchor: .center)
        }
    }

    /// Two columns once there is room for two (iPad, full or two-thirds
    /// width) and the screen is a tab. Split View's narrow panes report
    /// compact, and a sheet is too narrow, so both keep one column.
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var wide: Bool { embedded && sizeClass == .regular }

    @ViewBuilder
    private var chartColumn: some View {
        hero
        if !chart.isTimeKnown { timeUnknownNotice }
        signRows
        MainChartSection(
            chart: chart, store: store, selection: $selection, selectedHouse: $selectedHouse,
            script: script, switchable: embedded, onAsk: askFromHouse
        )
        // Last in this column on iPhone, one scroll from the chart.
        if embedded && !wide { exploreMore }
    }

    /// Every other chart. Only as a tab: its rows open inside this stack, and
    /// its dasha row and Ask buttons need the other tabs behind it.
    private var exploreMore: some View {
        ExploreMoreSection(chart: chart, store: store, script: script,
                           onAddBirthTime: { showAddTime = true }, onOpen: { explored = $0 })
    }

    @ViewBuilder
    private var detailColumn: some View {
        // First in this column on the wide layout, so the chart keeps its column.
        if embedded && wide { exploreMore }
        // Nothing while the chart on the switch is loading or out of reach.
        if let shown {
            ChartPlanetTable(reading: shown, script: script, onSelect: { selectedHouse = $0 })
        }
        dashaBlock
        // Only as a tab: a match opens inside this stack, and its Ask
        // button needs the Ask tab behind it.
        if embedded {
            MatchSection(firstName: details.firstName)
                .padding(.top, wide ? 0 : 20)
        }
        footer
        // Where someone new goes first to see their chart.
        if embedded {
            SponsorCardView(placement: "kundli_ios")
                .padding(.top, 24)
        }
    }

    /// Into Ask with the question waiting, to edit or send. Only as a tab:
    /// as a sheet there is no Ask tab behind it to switch to.
    private var askFromHouse: ((String) -> Void)? {
        guard embedded else { return nil }
        let navigator = navigator
        return { question in navigator.ask(question, false) }
    }

    // MARK: - Hero

    /// The lagna as the screen's one large word, in an outlined card with an
    /// orbit behind it. The whole diagram is oriented from the lagna, so it
    /// leads.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text("Birth chart")
                            .font(.scaled(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    namesMenu
                }
                if embedded {
                    Text("Where every planet sat the moment you were born. Tap a house to see what it holds.")
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(chart.isTimeKnown ? "Lagna (ascendant)" : "Chandra lagna (Moon sign)")
                    .font(.scaled(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 64)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    // Without a birth time the real lagna is a noon guess, so
                    // the hero shows the Moon's sign — what the chart below is
                    // then read from — in a quieter colour.
                    Text(chart.isTimeKnown ? chart.ascendantRashi.name(in: script) : rashiName(chart.moonSign))
                        .font(.brutDisplay(56))
                        .tracking(-56 * 0.035)
                        .foregroundStyle(chart.isTimeKnown ? Theme.accent : Theme.fg)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if chart.isTimeKnown {
                        Text(chart.ascendantDegreeText)
                            .font(.brutMono(13))
                            .foregroundStyle(Theme.accent.opacity(0.8))
                            .fixedSize()
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(details.fullName)
                        .font(.scaled(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                    Text("\(birthLine)\n\(details.placeName)")
                        .font(.brutMono(12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 12)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .topTrailing) {
                // Kept in the card's top corner, clear of the lagna's name.
                OrbitDecoration(color: Theme.fg.opacity(0.3))
                    .frame(width: 150, height: 96)
                    .offset(x: 6, y: -4)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .brutCard()
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                chart.isTimeKnown
                    ? L10n.string("Lagna \(chart.ascendantRashi.name(in: script)), \(chart.ascendantDegreeText). \(details.fullName), born \(birthLine), \(details.placeName)")
                    : L10n.string("Chandra lagna \(rashiName(chart.moonSign)). Ascendant unknown. \(details.fullName), born \(birthLine), \(details.placeName)")
            )
        }
    }

    // MARK: - Moon and Sun

    /// The other two facts a Vedic chart is identified by.
    private var signRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            DataRow(
                label: L10n.string("Chandra (Moon sign)"),
                value: rashiName(chart.moonSign),
                detail: script == .english ? nil : chart.moonSign
            )
            DataRow(
                label: L10n.string("Surya (Sun sign)"),
                value: rashiName(chart.sunSign),
                detail: script == .english ? nil : chart.sunSign
            )
        }
    }

    private var birthLine: String {
        chart.isTimeKnown
            ? L10n.string("\(formattedBirthDate) at \(details.birthTimeShort)")
            : L10n.string("\(formattedBirthDate), time unknown")
    }

    /// The chart that draws itself the first time it is seen: the birth
    /// chart, or (with no birth time) the same positions turned to the Moon.
    private var drawnChart: NatalChart {
        chart.isTimeKnown ? chart : chart.chandraLagna()
    }

    /// The chart the switch is on, as the table and the house sheet describe
    /// it. Nil while it needs the chart set and there is none.
    private var shown: ChartReading? {
        MainChart.shown(selection, chart: chart, set: store.set(for: chart))
    }

    // MARK: - Unknown time

    /// Says plainly what is missing and offers the fix.
    private var timeUnknownNotice: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "clock.badge.questionmark")
                    .font(.scaled(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("Ascendant uncertain: birth time unknown")
                    .font(.scaled(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(moonCaveat)
                .font(.brutBody(13))
                .foregroundStyle(Theme.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            SancharaPrimaryButton(title: L10n.string("Add birth time"), kind: .accent) { showAddTime = true }
                .accessibilityHint("Opens your birth details with the time picker")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutCard(fill: Theme.accent.opacity(0.06), line: Theme.accent.opacity(0.5))
    }

    private var moonCaveat: String {
        let base = L10n.string("The chart below is counted from the Moon, so houses are “from the Moon” rather than from the ascendant.")
        if let day = chart.moonDay, day.changesSign {
            return base + " " + L10n.string("The Moon moved from \(rashiName(day.startSign)) into \(rashiName(day.endSign)) that day, so even the Moon sign depends on the hour.")
        }
        return base + " " + L10n.string("The Moon stayed in \(rashiName(chart.moonSign)) all day, so the Moon sign is certain.")
    }

    private var formattedBirthDate: String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let day = parser.date(from: details.birthDate) else { return details.birthDate }
        let pretty = DateFormatter()
        pretty.locale = L10n.locale
        pretty.dateStyle = .long
        pretty.timeStyle = .none
        return pretty.string(from: day)
    }

    /// A dasha lord, which the API names in English, in the chosen script.
    private func grahaName(_ english: String) -> String {
        ChartPlanet.name(english: english, in: script)
    }

    /// "until Apr 2032", with the English name first when the value is not
    /// in English: "Venus · until Apr 2032".
    private func dashaDetail(_ lord: String, until end: String) -> String {
        let until = L10n.string("until \(shortDate(end))")
        return script == .english ? until : "\(lord) · \(until)"
    }

    private func rashiName(_ english: String) -> String {
        Rashi(english: english)?.name(in: script) ?? english
    }

    /// The names toggle: a capsule showing the current choice, opening a
    /// menu of the four, each written in its own script.
    private var namesMenu: some View {
        Menu {
            Picker("Names", selection: Binding(get: { script }, set: { chosenNames = $0 })) {
                ForEach(NameScript.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("Names")
                    .foregroundStyle(Theme.muted)
                Text(script.label)
                    .foregroundStyle(Theme.fg)
                Image(systemName: "chevron.down")
                    .font(.scaled(size: 10, weight: .bold))
                    .foregroundStyle(Theme.muted)
            }
            .font(.scaled(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background {
                Capsule().fill(Theme.fg.opacity(0.06))
                Capsule().strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
            }
            .contentShape(Capsule())
        }
        .accessibilityLabel(L10n.string("Planet and sign names: \(script.label)"))
        .accessibilityHint("Choose Sanskrit, Hindi, Gujarati or English")
    }

    // MARK: - Dasha

    @ViewBuilder
    private var dashaBlock: some View {
        if let dasha = chart.dasha {
            VStack(alignment: .leading, spacing: 0) {
                Text("Vimshottari dasha").eyebrow()
                    .padding(.bottom, 2)
                DataRow(
                    label: L10n.string("Mahadasha"),
                    value: grahaName(dasha.mahadasha),
                    detail: dashaDetail(dasha.mahadasha, until: dasha.mahadashaEnd)
                )
                DataRow(
                    label: L10n.string("Antardasha"),
                    value: grahaName(dasha.antardasha),
                    detail: dashaDetail(dasha.antardasha, until: dasha.antardashaEnd),
                    showsRule: false
                )
                ViewMoreRow(title: L10n.string("What the periods are")) { showPeriods = true }
                if embedded {
                    ViewMoreRow(title: L10n.string("See them on your life map"), showsTopRule: false) {
                        navigator.open(.life)
                    }
                }
            }
        }
    }

    private func shortDate(_ iso: String) -> String { Self.dashaMonth(iso) }

    /// "Apr 2032" in the app's language. The end is a calendar day, read and
    /// written in UTC so it never slides into the month before.
    static func dashaMonth(_ iso: String) -> String {
        guard let date = TimelineDate.parse(String(iso.prefix(10))) else { return iso }
        return TimelineDate.month.string(from: date)
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewMoreRow(
                title: L10n.string("Export as PDF"),
                systemImage: "square.and.arrow.up",
                isLoading: isPreparingPDF
            ) {
                Task { await exportPDF() }
            }

            if let errorMessage {
                BrutNotice(text: errorMessage)
            }

            if let ayanamsa = chart.ayanamsa {
                Text("Sidereal, Lahiri ayanamsa \(String(format: "%.2f", ayanamsa))°. Computed with the Swiss Ephemeris.")
                    .font(.brutMono(10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func exportPDF() async {
        guard !isPreparingPDF else { return }
        isPreparingPDF = true
        errorMessage = nil
        defer { isPreparingPDF = false }
        do {
            let data = try await SancharaAPI.kundliPDF()
            let name = details.fullName.replacingOccurrences(of: " ", with: "-").lowercased()
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(name)-kundli.pdf")
            try data.write(to: url, options: .atomic)
            share = SharePayload(url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - House detail

/// What one house holds. A medium detent by default, because the common case is
/// a three-line answer and a full-height sheet over a chart you were just
/// pointing at is more dislocating than it is useful
/// (`sheets.md › Best practices`).
struct HouseDetailSheet: View {
    let house: KundliHouse
    /// Carries a question about this house to Ask. Nil hides the button —
    /// when the kundli is itself a sheet there is no Ask tab to go to.
    var onAsk: ((String) -> Void)? = nil
    /// True when houses are counted from the Moon: the Moon chart, which is
    /// the only chart without a birth time.
    var fromMoon = false
    /// The divisional chart the house is in, named in the question. Nil for
    /// the birth and Moon charts.
    var chartName: String? = nil
    /// The chart the house was picked on. When given it decides `fromMoon` and
    /// `chartName`, and each planet carries its marks in words, and for a
    /// divisional chart where it comes from rather than a birth degree.
    var reading: ChartReading? = nil
    /// False inside the full-screen chart, whose own closing takes this sheet
    /// down with it: one dismissal before Ask, not two.
    var closesItselfOnAsk = true

    private var countsFromMoon: Bool { reading?.fromMoon ?? fromMoon }
    private var namedChart: String? { reading?.chartName ?? chartName }

    @Environment(\.dismiss) private var dismiss
    @AppStorage(NameScript.storageKey) private var chosenNames: NameScript?
    private var script: NameScript { chosenNames ?? .followingLanguage }

    /// What the Ask button carries to Ask about this house.
    static func question(ordinal: String, rashi: String, domain: String, chartName: String?, fromMoon: Bool) -> String {
        let domain = domain.lowercased(with: L10n.locale)
        if let chartName {
            return L10n.string("What does my \(ordinal) house in \(chartName) (\(rashi)) say about \(domain)?")
        }
        return fromMoon
            ? L10n.string("Counting from my Moon, what does the \(ordinal) house (\(rashi)) say about \(domain)?")
            : L10n.string("What does my \(ordinal) house (\(rashi)) say about \(domain)?")
    }

    private var ordinal: String { Self.ordinal(house.number) }

    /// "1st", "2nd", "7th", "11th", in the app's language.
    static func ordinal(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        formatter.locale = L10n.locale
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Atmosphere(mood: .dusk)
                ScrollView {
                    details
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.scaled(size: 14, weight: .bold))
                        .foregroundStyle(Theme.fg)
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.bg)
    }

    /// Everything under the sheet's toolbar.
    var details: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text(countsFromMoon
                     ? (house.isLagna ? "House 1 · the Moon's sign" : "House \(house.number) from the Moon")
                     : (house.isLagna ? "House 1 · Lagna" : "House \(house.number)"))
                    .eyebrow()
                Text(house.rashi.name(in: script))
                    .font(.brutDisplay(44))
                    .tracking(-44 * 0.035)
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(house.rashi.english) · rashi \(house.rashi.number)")
                    .font(.brutMono(12))
                    .foregroundStyle(Theme.muted)
            }

            Text(house.domain)
                .font(.brutBody(15))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            if house.planets.isEmpty {
                Text("No graha sits here. An empty house is read through its lord and the aspects reaching it. Ask for a reading if you want that traced.")
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .brutBordered()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(house.planets.enumerated()), id: \.element.id) { index, planet in
                        if index > 0 {
                            BrutDivider()
                        }
                        HStack(spacing: 14) {
                            GlyphCircle(glyph: planet.glyph)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(planet.name(in: script) + (script == .english ? "" : " · \(planet.name)") + (planet.retrograde ? " ℞ " + L10n.string("retrograde") : ""))
                                    .font(.scaled(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.fg)
                                if let reading, reading.varga != nil {
                                    // Never a birth degree as if it were a place in this chart.
                                    if let from = reading.detail(planet, script: script) {
                                        Text(from)
                                            .font(.brutMono(12))
                                            .foregroundStyle(Theme.muted)
                                    }
                                } else {
                                    Text(planet.nakshatra.map { "\(planet.degreeText) · \($0)" } ?? planet.degreeText)
                                        .font(.brutMono(12))
                                        .foregroundStyle(Theme.muted)
                                }
                                if let words = reading?.words(planet.name), !words.isEmpty {
                                    Text(words.joined(separator: ", "))
                                        .font(.brutMono(12))
                                        .foregroundStyle(Theme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 12)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(reading?.spoken(planet, script: script) ?? planet.spokenDescription)
                    }
                }
                .overlay(alignment: .top) { BrutDivider() }
                .overlay(alignment: .bottom) { BrutDivider() }
            }

            if let onAsk {
                SancharaPrimaryButton(title: countsFromMoon ? L10n.string("Ask about the \(ordinal) from my Moon") : L10n.string("Ask Astrya about my \(ordinal) house"), kind: .accent) {
                    if closesItselfOnAsk { dismiss() }
                    onAsk(Self.question(
                        ordinal: ordinal, rashi: house.rashi.name(in: script), domain: house.domain,
                        chartName: namedChart, fromMoon: countsFromMoon
                    ))
                }
                .accessibilityHint("Opens Ask with this question ready to send")
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Glyph

/// A graha's glyph in a thin outlined circle: the round node the table and the
/// house sheet both use.
struct GlyphCircle: View {
    let glyph: String
    var size: CGFloat = 34

    var body: some View {
        Text(glyph)
            .font(.scaled(size: size * 0.48))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background {
                Circle().fill(Theme.fg.opacity(0.04))
                Circle().strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
            }
            .accessibilityHidden(true)
    }
}
