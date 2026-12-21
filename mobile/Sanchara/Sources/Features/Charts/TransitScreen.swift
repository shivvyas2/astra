import SwiftUI

/// What "Ask Astrya about this day" carries to Ask, and the row that offers it.
/// Days are told apart by calendar day in the chart's time zone, never by
/// instant and never in the phone's zone.
enum TransitQuestion {
    /// The row's words and the question it sends.
    struct Row: Equatable {
        let title: String
        let question: String
    }

    private enum Relation { case today, past, coming }

    private static func relation(of day: Date, to today: Date, timeZone: TimeZone) -> Relation {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        switch calendar.compare(day, to: today, toGranularity: .day) {
        case .orderedSame: return .today
        case .orderedAscending: return .past
        case .orderedDescending: return .coming
        }
    }

    /// "March 5, 2027" or "5 March 2027" by the region, always the month as a
    /// word: a numeric date means two different days in two regions.
    private static func written(_ day: Date, timeZone: TimeZone, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("dMMMMy")
        return formatter.string(from: day)
    }

    /// The question about `day`, in `locale`'s language, naming the date.
    static func text(for day: Date, today: Date, timeZone: TimeZone, locale: Locale) -> String {
        func say(_ resource: LocalizedStringResource) -> String {
            var resource = resource
            resource.locale = locale
            return String(localized: resource)
        }
        let date = written(day, timeZone: timeZone, locale: locale)
        switch relation(of: day, to: today, timeZone: timeZone) {
        case .today: return say("What does today's sky hold for me?")
        case .coming: return say("What does the sky on \(date) hold for me?")
        case .past: return say("What did the sky on \(date) hold for me?")
        }
    }

    /// Nil when there is no sky on screen to ask about, or no way to ask.
    static func row(skyMoment: Date?, today: Date, timeZone: TimeZone, canAsk: Bool,
                    locale: Locale = L10n.locale) -> Row? {
        guard canAsk, let skyMoment else { return nil }
        func say(_ resource: LocalizedStringResource) -> String {
            var resource = resource
            resource.locale = locale
            return String(localized: resource)
        }
        let isToday = relation(of: skyMoment, to: today, timeZone: timeZone) == .today
        return Row(
            title: isToday ? say("Ask Astrya about today") : say("Ask Astrya about this day"),
            question: text(for: skyMoment, today: today, timeZone: timeZone, locale: locale)
        )
    }
}

/// The sky on any day, drawn as a second layer over the birth chart: a row to
/// move through the days, a switch between counting from the Lagna and from
/// the Moon, the chart, its key, and the sky's planets in a list. It lives
/// inside `ChartScreen`, under the chart's title.
struct TransitScreen: View {
    let chart: NatalChart
    let script: NameScript
    /// The key starts open. Only pictures use it.
    var keyStartsOpen = false
    /// Opens Ask with a question. Nil hides the "Ask Astrya about this day" row.
    var onAsk: ((String) -> Void)?

    @State private var model: TransitModel
    @State private var selectedHouse: KundliHouse?
    @State private var choosing = false
    @Environment(\.scenePhase) private var scenePhase

    /// `model` is for pictures and tests; the screen otherwise makes its own.
    init(chart: NatalChart, script: NameScript, model: TransitModel? = nil, keyStartsOpen: Bool = false,
         onAsk: ((String) -> Void)? = nil) {
        self.chart = chart
        self.onAsk = onAsk
        self.script = script
        self.keyStartsOpen = keyStartsOpen
        _model = State(initialValue: model ?? TransitModel(chart: chart))
    }

    /// The date row's words: "Today" with no day chosen, else the date in the
    /// app's language on the Gregorian calendar.
    static func dateText(_ day: Date?, timeZone: TimeZone) -> String {
        guard let day else { return L10n.string("Today") }
        return longDate(day, timeZone: timeZone)
    }

    /// A date written out, never "Today": the list's heading and the
    /// spoken summary say which day the sky is for.
    static func longDate(_ date: Date, timeZone: TimeZone) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: L10n.locale,
                                        calendar: Calendar(identifier: .gregorian), timeZone: timeZone))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            dateRow
            reference
            VStack(alignment: .leading, spacing: 10) {
                chartArea
                // Only the line fades in and out; the chart redraws as it is.
                VStack(alignment: .leading, spacing: 0) {
                    if let older = model.olderSky {
                        olderLine(older)
                            .transition(.opacity)
                    }
                }
                .animation(Theme.ease, value: model.olderSky)
            }
            Text(ChartCatalogue.entry(.transit).about)
                .font(.brutBody(13))
                .foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            askRow
            if model.sky != nil {
            ChartKey(
                planets: chart.planets.map(\.name),
                hasRetrograde: chart.planets.contains(where: \.retrograde) || model.overlay.contains(where: \.retrograde),
                fromMoon: !chart.isTimeKnown,
                script: script,
                hasOverlay: true,
                open: keyStartsOpen
            )
            skyList
            }
        }
        .houseSheet(selected: $selectedHouse, reading: reading, onAsk: nil, closesItselfOnAsk: false)
        .sheet(isPresented: $choosing) {
            TransitDatePicker(model: model)
        }
        // One load when the screen first shows this chart. Keyed by the
        // chart alone, which a load cannot change; the load runs outside this
        // view's task, so leaving never cancels it. The date row's buttons
        // drive every later load.
        .task(id: KundliReveal.key(for: chart)) {
            let model = model
            Task { await model.load() }
        }
        // Back in the foreground on today: the hour may have turned, or the
        // day. Free within the hour, since the sky is kept by the hour.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, model.day == nil else { return }
            let model = model
            Task { await model.load() }
        }
    }

    /// Asks about the day on screen: the sky drawn, which is not always the
    /// day in the date row while another one loads.
    @ViewBuilder
    private var askRow: some View {
        if let onAsk,
           let row = TransitQuestion.row(skyMoment: model.skyMoment, today: Date(),
                                         timeZone: model.timeZone, canAsk: true) {
            ViewMoreRow(title: row.title) { onAsk(row.question) }
                .accessibilityHint(L10n.string("Opens Ask with this question ready to send"))
        }
    }

    /// Under the chart, when the sky drawn is not the day in the row: the day
    /// on its way, or the day drawn and a way to try again.
    @ViewBuilder
    private func olderLine(_ older: TransitModel.OlderSky) -> some View {
        switch older {
        case .loading(let day):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.muted)
                Text(L10n.string("Loading the sky for \(Self.longDate(day, timeZone: model.timeZone))…"))
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        case .offline(let showing):
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("This is the sky for \(Self.longDate(showing, timeZone: model.timeZone)). The newer one could not be loaded."))
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                TransitLink(title: L10n.string("Try again")) {
                    let model = model
                    Task { await model.load() }
                }
            }
        }
    }

    /// The birth chart under the sky, as the house sheet describes it.
    private var reading: ChartReading? {
        let id: ChartID = model.countsFromMoon ? .moon : .birth
        return ChartReading(id: id, chart: model.base, varga: nil, birth: chart, marks: ChartMarks.birth(chart))
    }

    // MARK: - The date row

    /// Previous and next at the edges, the date centred on the row's full
    /// width, and Back to today under it when another day is shown. Its line
    /// is kept, at the text's own height, when it is hidden, so the page does
    /// not move.
    private var dateRow: some View {
        let model = model
        return VStack(spacing: 6) {
            ZStack {
                HStack {
                    if model.canStep(days: -1) {
                        CircleButton(systemImage: "chevron.left", label: L10n.string("Previous day")) {
                            Task { await model.step(days: -1) }
                        }
                    }
                    Spacer(minLength: 0)
                    if model.canStep(days: 1) {
                        CircleButton(systemImage: "chevron.right", label: L10n.string("Next day")) {
                            Task { await model.step(days: 1) }
                        }
                    }
                }
                Button {
                    choosing = true
                } label: {
                    HStack(spacing: 6) {
                        Text(Self.dateText(model.day, timeZone: model.timeZone))
                            .font(.scaled(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Image(systemName: "chevron.down")
                            .font(.scaled(size: 11, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Clear of the arrows either side.
                .padding(.horizontal, 52)
                .accessibilityLabel(L10n.string("Choose a date"))
                .accessibilityValue(Self.dateText(model.day, timeZone: model.timeZone))
            }
            .frame(minHeight: 44)
            TransitLink(title: L10n.string("Back to today"), systemImage: "arrow.uturn.backward",
                        tint: Theme.accent) {
                Task { await model.today() }
            }
            .opacity(model.day == nil ? 0 : 1)
            .disabled(model.day == nil)
            .accessibilityHidden(model.day == nil)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Counting

    @ViewBuilder
    private var reference: some View {
        if model.offersReference {
            BrutSegmented(
                options: [(TransitModel.Reference.lagna, L10n.string("From the Lagna")),
                          (.moon, L10n.string("From the Moon"))],
                selection: Binding(get: { model.reference }, set: { model.reference = $0 })
            )
        } else {
            Text("Chandra chart · houses from the Moon").eyebrow()
        }
    }

    // MARK: - The chart

    @ViewBuilder
    private var chartArea: some View {
        if model.sky != nil {
            let base = model.base
            let overlay = model.overlay
            ZoomableChart(title: ChartCatalogue.entry(.transit).title) { fullScreen in
                if fullScreen {
                    KundliChartView(chart: base, selected: .constant(nil), script: script, overlay: overlay)
                } else {
                    KundliChartView(chart: base, selected: $selectedHouse, script: script, overlay: overlay)
                        // When a new sky lands, and only then, its planets glide
                        // to their new houses; under Reduce Motion they cross-fade.
                        // Keyed by the sky itself, so picking a day moves nothing
                        // until that day's sky is here.
                        .animation(Self.skyMotion, value: model.sky?.at)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(summary)
            .padding(14)
            .brutCard()
        } else if model.state == .offline {
            VStack(alignment: .leading, spacing: 12) {
                BrutNotice(text: L10n.string("The sky for this day needs a connection."), tone: .info)
                SancharaSecondaryButton(title: L10n.string("Try again")) {
                    let model = model
                    Task { await model.load() }
                }
            }
        } else {
            ProgressView()
                .tint(Theme.muted)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .padding(14)
                .brutCard()
                .accessibilityLabel(L10n.string("Loading your chart"))
        }
    }

    /// How the sky's planets move to a new day: the app's easing, or a short
    /// cross-fade under Reduce Motion, where `Theme.ease` is nil.
    static var skyMotion: Animation {
        Theme.ease ?? .easeInOut(duration: ChartTravel.fade)
    }

    /// What VoiceOver says for the chart: the day, then each sky planet by house.
    private var summary: String {
        let date = model.skyMoment.map { Self.longDate($0, timeZone: model.timeZone) } ?? ""
        let planets = model.overlay.map {
            L10n.string("\($0.name(in: script)) in house \($0.house)")
        }.joined(separator: "; ")
        return !model.countsFromMoon
            ? L10n.string("The sky on \(date), over your birth chart: \(planets).")
            : L10n.string("The sky on \(date), counted from your Moon: \(planets).")
    }

    // MARK: - The list

    private var skyList: some View {
        let fromMoon = model.countsFromMoon
        return VStack(alignment: .leading, spacing: 10) {
            if let moment = model.skyMoment {
                Text(L10n.string("In the sky on \(Self.longDate(moment, timeZone: model.timeZone))")).eyebrow()
                    .accessibilityAddTraits(.isHeader)
            }
            TableBand(leading: L10n.string("Graha"), trailing: L10n.string("Sign · House"))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(model.overlay.enumerated()), id: \.element.id) { index, planet in
                    if index > 0 { BrutDivider() }
                    skyRow(planet, fromMoon: fromMoon)
                }
            }
            .padding(.horizontal, 4)
            .overlay(alignment: .bottom) { BrutDivider() }
        }
    }

    /// One sky planet, in the look of the planet table's rows.
    private func skyRow(_ planet: ChartPlanet, fromMoon: Bool) -> some View {
        let sign = ChartReading.rashiName(planet.sign, script)
        let house = fromMoon ? L10n.string("\(planet.house) from Moon") : L10n.string("House \(planet.house)")
        let retrograde = planet.retrograde && !["Rahu", "Ketu"].contains(planet.name)
        return HStack(spacing: 12) {
            GlyphCircle(glyph: planet.glyph)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(planet.name(in: script) + (retrograde ? " ℞" : ""))
                    .font(.scaled(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.violet)
                if script != .english {
                    Text(planet.name)
                        .font(.scaled(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(sign)
                    .font(.brutMono(12))
                    .foregroundStyle(Theme.fg)
                Text(house)
                    .font(.brutMono(11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 54)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ([planet.name(in: script), sign, house] + (retrograde ? [L10n.string("retrograde")] : [])).joined(separator: ", ")
        )
    }
}

/// A text action drawn at its text's size, with a hit area of at least 44 by
/// 44 points around it. The area is a clear background, which takes taps but
/// not room, so the line it sits on stays as tall as its text.
struct TransitLink: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Theme.fg
    /// Tints the hit area. Only pictures use it.
    var showsTarget = false
    let action: () -> Void

    /// The smallest side of the area a finger can hit.
    static let target: CGFloat = 44

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.scaled(size: 13, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.scaled(size: 14, weight: .semibold))
            }
            .foregroundStyle(tint)
            .background {
                Rectangle()
                    .fill(showsTarget ? Theme.ember.opacity(0.3) : .clear)
                    .frame(minWidth: Self.target, minHeight: Self.target)
                    .contentShape(Rectangle())
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// The system calendar in a sheet, held to 1900 through 2100. Done shows the
/// day picked; closing the sheet any other way keeps the day shown.
private struct TransitDatePicker: View {
    let model: TransitModel
    @State private var picked: Date
    @Environment(\.dismiss) private var dismiss

    init(model: TransitModel) {
        self.model = model
        _picked = State(initialValue: model.moment)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Atmosphere(mood: .dusk)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Choose a date")
                            .brutHeading(28)
                            .accessibilityAddTraits(.isHeader)
                        DatePicker("Choose a date", selection: $picked, in: model.range, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .environment(\.timeZone, model.timeZone)
                            .environment(\.locale, L10n.locale)
                            .environment(\.calendar, Calendar(identifier: .gregorian))
                            .colorScheme(.dark)
                            .tint(Theme.accent)
                        SancharaPrimaryButton(title: L10n.string("Done")) {
                            let model = model
                            let picked = picked
                            dismiss()
                            Task { await model.pick(picked) }
                        }
                    }
                    .padding(24)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .font(.scaled(size: 14, weight: .bold))
                        .foregroundStyle(Theme.fg)
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.bg)
    }
}
