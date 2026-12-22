import SwiftUI

/// The life map: every Vimshottari period from birth, with the moments the
/// user has pinned into them.
///
/// The bands are laid out in *information* proportion, not time proportion: a
/// period is as tall as what happened in it. A 20-year mahadasha with nothing
/// pinned should not dwarf the year the user got married. Time is carried by
/// the year range and the "N years" caption instead.
struct TimelineView: View {
    /// True when this screen sits in the tab bar rather than in a sheet: no
    /// "Done" button, no navigation title, and a header at the top of the
    /// scroll that says what the screen is for.
    var embedded = false

    @State private var store = TimelineStore()
    @State private var expanded: Set<String> = []
    @State private var showAdd = false
    @State private var pendingDelete: LifeEvent?
    @State private var showExplainer = false
    @State private var showKeyDates = false
    /// The period last chosen in the scrubber; nil means "the one running now".
    @State private var scrubbed: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navigator) private var navigator

    /// How much of the top the pinned scrubber covers, so a period scrolled
    /// to from it lands just below it rather than underneath.
    private static let scrubberHeight: CGFloat = 64

    var body: some View {
        NavigationStack {
            ZStack {
                Atmosphere(mood: .violet)
                content
            }
            .clearsTabBar(active: embedded)
            .navigationTitle(embedded ? "" : L10n.string("Your life"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") { dismiss() }
                            .font(.scaled(size: 14, weight: .bold))
                            .foregroundStyle(Theme.fg)
                    }
                }
                if !titleRowShows {
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 8) {
                            BrutIconButton(systemImage: "calendar", label: L10n.string("Key dates")) { showKeyDates = true }
                            BrutIconButton(systemImage: "plus", label: L10n.string("Pin a moment")) { showAdd = true }
                                .disabled(store.state != .ready)
                            if embedded { ProfileAvatarButton() }
                        }
                    }
                }
            }
            // As a tab the title row carries these buttons and You, as on
            // Today. Until it shows (loading, an error), the bar keeps them.
            .toolbar(titleRowShows ? .hidden : .automatic, for: .navigationBar)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
        .tint(Theme.fg)
        .presentationBackground(Theme.bg)
        .task { await store.load() }
        .sheet(isPresented: $showKeyDates) {
            KeyDatesView()
        }
        .sheet(isPresented: $showExplainer) {
            PeriodExplainerView()
        }
        .sheet(isPresented: $showAdd) {
            AddMomentView(birthDate: store.birthDate, today: store.today) { event in
                Task { await store.add(event) }
            }
        }
        .sheet(isPresented: Binding(
            get: { !store.candidates.isEmpty },
            set: { if !$0 { store.candidates = [] } }
        )) {
            CandidatesView(store: store)
        }
    }

    /// The title row is drawn only on the timeline itself, as a tab.
    private var titleRowShows: Bool { embedded && store.state == .ready }

    @ViewBuilder
    private var content: some View {
        switch store.state {
        case .loading:
            ProgressView().tint(Theme.muted)
        case .needsProfile:
            VStack(spacing: 16) {
                message(L10n.string("Add your birth details first. The timeline is computed from them."))
                SancharaSecondaryButton(title: L10n.string("Add birth details in You")) {
                    if !embedded { dismiss() }
                    navigator.open(.you)
                }
                .frame(maxWidth: 280)
            }
        case .failed(let text):
            VStack(spacing: 16) {
                message(text)
                SancharaSecondaryButton(title: L10n.string("Try again")) { Task { await store.load() } }
                    .frame(maxWidth: 240)
            }
        case .ready:
            timeline
        }
    }

    private var timeline: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    if embedded {
                        TabTitle(L10n.string("Life"), mark: .saturn) {
                            BrutIconButton(systemImage: "calendar", label: L10n.string("Key dates")) { showKeyDates = true }
                            BrutIconButton(systemImage: "plus", label: L10n.string("Pin a moment")) { showAdd = true }
                                .disabled(store.state != .ready)
                            ProfileAvatarButton()
                        }
                        .padding(.bottom, 20)
                    }
                    if store.canOfferScan { scanOffer }
                    if let now = store.now, let band = store.currentBand {
                        NowCard(
                            now: now,
                            band: band,
                            today: store.today,
                            isWriting: store.isExplaining,
                            onExplain: { showExplainer = true },
                            onAsk: { askAbout(now) }
                        )
                        .padding(.bottom, 24)
                    }
                    if hasNoMoments { firstMomentHint }
                    Section {
                        // One plain stack, not lazy rows: there are only nine
                        // or ten periods, and every one must exist for the
                        // scrubber to be able to scroll to it.
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(store.periods) { band in
                                BandRow(
                                    band: band,
                                    today: store.today,
                                    events: store.eventsIn(band),
                                    isExpanded: expanded.contains(band.id),
                                    onToggle: { toggle(band) },
                                    onDelete: { pendingDelete = $0 }
                                )
                                .id(band.id)
                                .overlay(alignment: .top) {
                                    // The scrubber's landing mark: starts a
                                    // scrubber's height above the band.
                                    Color.clear
                                        .frame(height: Self.scrubberHeight + 1)
                                        .id(Self.landing(band.id))
                                        .padding(.top, -Self.scrubberHeight)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        footer
                    } header: {
                        if store.periods.count > 1 {
                            periodScrubber(proxy)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, embedded ? 8 : 0)
                .padding(.bottom, 32)
                .readableColumn(720)
            }
            .refreshable { await store.load() }
            .onAppear {
                // Open on the present, not on birth — "where am I now" is the
                // question people arrive with. The past is one scroll up.
                // With the card on top the present is already at the top of
                // the scroll; jump only when the offer pushes it down.
                guard store.now == nil, let current = store.currentBand else { return }
                proxy.scrollTo(current.id, anchor: .center)
            }
        }
        .confirmationDialog(
            pendingDelete.map { L10n.string("Remove “\($0.title)”?") } ?? "",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button(L10n.string("Remove"), role: .destructive) {
                if let event = pendingDelete { Task { await store.remove(event) } }
                pendingDelete = nil
            }
            Button(L10n.string("Keep"), role: .cancel) { pendingDelete = nil }
        }
    }

    /// True once the periods have loaded and not one moment is pinned in any
    /// of them: the moment to say what the "+" is for.
    private var hasNoMoments: Bool {
        !store.periods.isEmpty && store.periods.allSatisfy { store.eventsIn($0).isEmpty }
    }

    /// The empty timeline's way forward: pin one real moment.
    private var firstMomentHint: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pin your first moment")
                .font(.brutTitle(18))
                .foregroundStyle(Theme.fg)
            Text("A move, a job, a loss, a wedding. Each one you place sharpens the readings for the periods around it.")
                .font(.brutBody(14))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            SancharaPrimaryButton(title: L10n.string("Pin a moment"), kind: .accent) { showAdd = true }
                .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutCard()
        .padding(.bottom, 28)
    }

    private static func landing(_ id: String) -> String { "landing-\(id)" }

    /// The periods as a strip of names and years, pinned above the list as
    /// it scrolls. Choosing one scrolls the list to it and opens it.
    private func periodScrubber(_ proxy: ScrollViewProxy) -> some View {
        MonthScrubber(
            items: store.periods.map { (id: $0.id, label: "\(ChartPlanet.displayName($0.lord)) \($0.startYear)") },
            selection: Binding(
                get: { scrubbed ?? store.currentBand?.id ?? store.periods.first?.id ?? "" },
                set: { id in
                    scrubbed = id
                    withAnimation(Theme.ease) {
                        expanded.insert(id)
                        proxy.scrollTo(Self.landing(id), anchor: .top)
                    }
                }
            ),
            tint: Theme.violet,
            accessibilityName: L10n.string("Jump to a period")
        )
        .padding(.top, 6)
        .frame(height: Self.scrubberHeight, alignment: .bottom)
        .background {
            // Full-bleed, past the list's side padding, so rows scroll
            // cleanly under it. Frosted, like the bar above it, so the pinned
            // strip takes the screen's colour instead of cutting a black band.
            Rectangle().fill(.ultraThinMaterial)
                .padding(.horizontal, -16)
                .overlay(alignment: .bottom) {
                    BrutDivider().padding(.horizontal, -16)
                }
        }
        .padding(.bottom, 16)
    }

    /// Carries the running period to Ask as a question, sent at once.
    private func askAbout(_ now: NowPeriod) {
        if !embedded { dismiss() }
        // Sent as the person's own question, so it is in their language.
        let lord = ChartPlanet.displayName(now.lord)
        let sub = ChartPlanet.displayName(now.antardasha)
        navigator.ask(
            L10n.string("I'm in my \(lord) mahadasha, \(sub) sub-period. What does it mean for me right now, and what should I do with it?"),
            true
        )
    }

    private func toggle(_ band: DashaBand) {
        withAnimation(Theme.ease) {
            if expanded.contains(band.id) { expanded.remove(band.id) } else { expanded.insert(band.id) }
        }
    }

    /// The offer to seed the timeline from what the user has already told us,
    /// so it is never an empty grid asking for homework. It comes back once
    /// they have said enough new things for another look to be worth it.
    private var scanOffer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.isRescan ? "You've told me more since last time" : "Fill this in from our conversations")
                .font(.brutTitle(16))
                .foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            Text(store.isRescan
                 ? "I can look through the new conversations for moments to add. You decide what stays."
                 : "You've mentioned things that happened to you. I can find them and place them against your chart. You decide what stays.")
                .font(.brutBody(13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            SancharaPrimaryButton(title: store.isRescan ? L10n.string("Find new moments") : L10n.string("Find my moments"), isLoading: store.isScanning) {
                Task { await store.scan() }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutCard(line: Theme.accent.opacity(0.6))
        .padding(.bottom, 20)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Periods are Vimshottari dasha, computed from your Moon's exact position at birth.")
                .font(.brutMono(11, weight: .regular))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button { showExplainer = true } label: {
                HStack(spacing: 6) {
                    Text("What are these periods?")
                    Image(systemName: "chevron.right")
                        .font(.scaled(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
        }
        .padding(.top, 20)
        .padding(.leading, 28)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.brutBody(14))
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 300)
            .padding(.horizontal, 24)
    }
}

// MARK: - Where you are now

/// The present, answered before anything else: the pair running today, how far
/// through it is, and what it means for this person. The band below repeats
/// the dates; this card is the one place the meaning of *now* is spelled out.
private struct NowCard: View {
    let now: NowPeriod
    let band: DashaBand
    let today: String
    /// True while the server is writing meanings, so an empty card can say
    /// "writing" rather than looking broken.
    let isWriting: Bool
    var onExplain: () -> Void = {}
    var onAsk: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Where you are now").eyebrow()

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    lordText
                    subText
                }
                VStack(alignment: .leading, spacing: 2) {
                    lordText
                    subText
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 8)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(now.displayPairLabel)

            DataRow(label: L10n.string("Main period"), value: "\(band.startYear) – \(band.endYear)", valueSize: 22)
            StatRow(
                label: L10n.string("Progress"),
                systemImage: "chart.line.uptrend.xyaxis",
                value: "\(counted ?? percent)",
                unit: "%",
                showsRule: false
            )

            InkedProgressBar(progress: band.progress(today: today), key: "life.now.\(band.id)", onPlay: countUp)
                .accessibilityHidden(true)
                .padding(.bottom, 4)

            StatRow(
                label: L10n.string("Years left"),
                systemImage: "hourglass",
                value: yearsLeft,
                unit: L10n.string("years"),
                caption: L10n.string("until \(band.endYear)")
            )
            .padding(.bottom, 16)

            if let meaning = now.meaning, !meaning.isEmpty {
                Text(meaning)
                    .font(.brutBody(15))
                    .foregroundStyle(Theme.fg)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(isWriting ? "Writing what this means for you…" : "A meaning for this period will appear here.")
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
            }

            VStack(spacing: 0) {
                ViewMoreRow(title: L10n.string("Why this period matters"), action: onExplain)
                ViewMoreRow(
                    title: L10n.string("Ask about \(ChartPlanet.displayName(now.lord))–\(ChartPlanet.displayName(now.antardasha))"),
                    systemImage: "arrow.up.right",
                    showsTopRule: false,
                    tint: Theme.accent,
                    action: onAsk
                )
            }
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var percent: Int { Int(band.progress(today: today) * 100) }

    /// Counts the figure up beside the bar. Never while VoiceOver is reading:
    /// it should only ever hear the real one.
    @State private var counted: Int?
    private func countUp() {
        guard !UIAccessibility.isVoiceOverRunning, percent > 0 else { return }
        counted = 0
        Task {
            let began = Date.now
            while let shown = counted, shown < percent {
                try? await Task.sleep(for: .milliseconds(33))
                let t = Ink.phase(Date.now.timeIntervalSince(began), LifeInk.barFrom, LifeInk.barTo)
                counted = Int((Double(percent) * Ink.easeInOut(t)).rounded(.down))
                if t >= 1 { break }
            }
            counted = nil
        }
    }

    /// Years until the main period ends, to one decimal: "6.4".
    private var yearsLeft: String {
        guard let end = TimelineDate.parse(band.end), let now = TimelineDate.parse(today) else {
            return "–"
        }
        let years = max(0, end.timeIntervalSince(now) / (365.25 * 86_400))
        return String(format: "%.1f", years)
    }

    private var lordText: some View {
        Text(ChartPlanet.displayName(now.lord))
            .font(.brutDisplay(56))
            .tracking(-56 * 0.035)
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var subText: some View {
        Text(verbatim: "– \(ChartPlanet.displayName(now.antardasha))")
            .font(.brutDisplay(24))
            .tracking(-24 * 0.03)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
    }
}

// MARK: - One mahadasha

private struct BandRow: View {
    let band: DashaBand
    let today: String
    let events: [LifeEvent]
    let isExpanded: Bool
    let onToggle: () -> Void
    let onDelete: (LifeEvent) -> Void

    /// The row inking itself: 0 while it does, 1 at rest.
    @State private var rest: Double = 1
    @State private var began: Date?
    /// Sub-periods whose third level is open, by lord and start date so a
    /// reload neither collapses nor mis-opens a row.
    @State private var openSubs: Set<String> = []

    /// Periods that have not happened yet recede rather than disappear: seeing
    /// the shape of the rest of your life is part of the point.
    private var isFuture: Bool { !band.isPast && !band.isCurrent }
    private var tint: Color { band.isCurrent ? Theme.accent : Theme.fg }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            spine
            VStack(alignment: .leading, spacing: 0) {
                header
                if band.isCurrent { progressBar.padding(.top, 10) }
                if isExpanded {
                    if let meaning = band.meaning, !meaning.isEmpty {
                        Text(meaning)
                            .font(.brutBody(13))
                            .foregroundStyle(Theme.fg)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 10)
                            // A meaning written before the moments changed is
                            // still shown — dimmed, and about to be replaced.
                            .opacity(band.stale ? 0.6 : 1)
                    }
                    antardashaList.padding(.top, 14)
                }
                if !events.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(events) { event in
                            EventRow(event: event, onDelete: { onDelete(event) })
                        }
                    }
                    .padding(.top, 12)
                }
            }
            .padding(.bottom, 28)
        }
        .opacity(isFuture ? 0.45 : 1)
        .onChange(of: band.antardashas) { openSubs.formIntersection(thirdLevelIDs) }
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }

    /// The continuous line down the left, with a round node at each period:
    /// lime and filled for the one running now, outlined otherwise.
    private var spine: some View {
        restingSpine
            .opacity(rest)
            .overlay {
                if let began {
                    InkCanvas(start: began) { context, size, t in
                        LifeInk.drawRow(in: context, size: size, at: t, current: band.isCurrent, seed: Double(band.lord.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 97))
                    }
                }
            }
            .frame(width: 20)
            .padding(.trailing, 10)
            .accessibilityHidden(true)
            .background(alignment: .top) {
                // The node's own height: a tall open band still starts as
                // soon as its first lines are on screen.
                Color.clear.frame(height: 40).onFirstVisible(1, ink)
            }
    }

    private var thirdLevelIDs: Set<String> {
        Set(band.antardashas.filter(\.hasThirdLevel).map(\.id))
    }

    private var momentKey: String { "life.band.\(band.id)" }

    private func ink() {
        guard MotionGate.shouldPlay(momentKey, .oncePerLaunch) else { return }
        MotionGate.recordPlayed(momentKey, .oncePerLaunch)
        rest = 0
        began = .now
        withAnimation(.easeInOut(duration: 0.4).delay(LifeInk.settleAt + 0.2)) { rest = 1 }
        Task {
            try? await Task.sleep(for: .seconds(LifeInk.duration))
            began = nil
        }
    }

    private var restingSpine: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(Theme.line)
                .frame(width: Theme.lineWidth)
                .frame(maxHeight: .infinity)
            Group {
                if band.isCurrent {
                    Circle().fill(Theme.accent)
                } else {
                    Circle()
                        .fill(Theme.bg)
                        .overlay(Circle().strokeBorder(Theme.lineStrong.opacity(0.6), lineWidth: Theme.lineWidth))
                }
            }
            .frame(width: 10, height: 10)
            .padding(.top, 12)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(ChartPlanet.displayName(band.lord))
                    .font(.brutDisplay(26))
                    .tracking(-26 * 0.03)
                    .foregroundStyle(tint)
                if band.isCurrent {
                    BrutTag(text: L10n.string("Now"))
                }
                Spacer(minLength: 8)
                Text(verbatim: "\(band.startYear) – \(band.endYear)")
                    .font(.brutMono(13))
                    .foregroundStyle(Theme.muted)
            }
            if let theme = band.theme, !theme.isEmpty {
                Text(theme)
                    .font(.brutBody(14))
                    .foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                Text("\(band.years) years")
                if band.eventCount > 0 {
                    Text(verbatim: "·")
                    Text("\(band.eventCount) moments")
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.scaled(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
            }
            .font(.brutMono(11, weight: .regular))
            .foregroundStyle(Theme.muted)
            .frame(minHeight: 32)
        }
        .padding(.top, 2)
    }

    private var progressBar: some View {
        InkedProgressBar(progress: band.progress(today: today), key: "life.bar.\(band.id)")
            .accessibilityLabel(L10n.string("\(Int(band.progress(today: today) * 100)) percent through this period"))
    }

    private var antardashaList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Sub-periods").eyebrow()
                .padding(.bottom, 6)
            ForEach(Array(band.antardashas.enumerated()), id: \.offset) { index, sub in
                SubPeriodRow(
                    bandLord: band.lord, sub: sub, today: today,
                    isOpen: openSubs.contains(sub.id),
                    onToggle: {
                        withAnimation(Theme.ease) {
                            if openSubs.contains(sub.id) { openSubs.remove(sub.id) } else { openSubs.insert(sub.id) }
                        }
                    }
                )
                if index < band.antardashas.count - 1 {
                    BrutDivider()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutBordered()
    }
}

// MARK: - One sub-period

/// A sub-period line. With a third level it is a button that opens the
/// pratyantar list beneath it; without one it is the plain line it always was.
struct SubPeriodRow: View {
    let bandLord: String
    let sub: DashaBand.SubPeriod
    let today: String
    let isOpen: Bool
    let onToggle: () -> Void

    private var isNow: Bool { sub.start <= today && today < sub.end }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if sub.hasThirdLevel {
                Button(action: onToggle) { line(showsChevron: true) }
                    .buttonStyle(.plain)
                    .accessibilityValue(isOpen ? L10n.string("Open") : L10n.string("Closed"))
                    .accessibilityAddTraits(isNow ? .isSelected : [])
                if isOpen { thirdLevel }
            } else {
                line(showsChevron: false)
                    .accessibilityAddTraits(isNow ? .isSelected : [])
            }
        }
    }

    private func line(showsChevron: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            if isNow {
                Circle().fill(Theme.accent).frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }
            Text(verbatim: "\(ChartPlanet.displayName(bandLord))–\(ChartPlanet.displayName(sub.lord))")
                .font(.scaled(size: 14, weight: isNow ? .semibold : .regular))
                .foregroundStyle(isNow ? Theme.accent : Theme.fg)
                .lineLimit(1)
            Spacer(minLength: 8)
            // The range keeps its room; the lord pair truncates first.
            if let range = sub.rangeLabel {
                Text(verbatim: range)
                    .font(.brutMono(11, weight: .regular))
                    .foregroundStyle(isNow ? Theme.accent : Theme.muted)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }
            // Drawn on every row, and hidden where there is nothing to open, so
            // all the ranges end at the same edge.
            Image(systemName: "chevron.down")
                .font(.scaled(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .opacity(showsChevron ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .frame(minHeight: showsChevron ? 44 : 0)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "lord, start to end", or the lord alone when the dates are unreadable.
    private func spoken(_ p: Pratyantar, range: String?) -> String {
        let lord = ChartPlanet.displayName(p.lord)
        guard let range else { return lord }
        return L10n.string("\(lord), \(range)")
    }

    private var thirdLevel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Third level").eyebrow()
                .padding(.bottom, 4)
            ForEach(Array((sub.pratyantars ?? []).enumerated()), id: \.offset) { _, p in
                let now = p.contains(today: today)
                let range = p.rangeLabel
                HStack(alignment: .firstTextBaseline) {
                    if now {
                        Circle().fill(Theme.accent).frame(width: 5, height: 5)
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: ChartPlanet.displayName(p.lord))
                        .font(.scaled(size: 13, weight: now ? .semibold : .regular))
                        .foregroundStyle(now ? Theme.accent : Theme.fg.opacity(0.8))
                    Spacer(minLength: 8)
                    if let range {
                        Text(verbatim: range)
                            .font(.brutMono(11, weight: .regular))
                            .foregroundStyle(now ? Theme.accent : Theme.muted)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(p, range: range))
                .accessibilityAddTraits(now ? .isSelected : [])
            }
        }
        .padding(.leading, 14)
        .padding(.bottom, 8)
        // Reading the list is not a request to close the card around it.
        .contentShape(Rectangle())
        .onTapGesture {}
        .transition(.opacity)
    }
}

// MARK: - One pinned moment

private struct EventRow: View {
    let event: LifeEvent
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .strokeBorder(Theme.accent, lineWidth: 1.5)
                .frame(width: 9, height: 9)
                .padding(.top, 5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title)
                    .font(.scaled(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(event.dateLabel)
                    if let during = event.duringLabel {
                        Text(verbatim: "·")
                        Text(during)
                    }
                }
                .font(.brutMono(11, weight: .regular))
                .foregroundStyle(Theme.muted)
                if let note = event.note, !note.isEmpty {
                    Text(note)
                        .font(.brutBody(12))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Remove", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }
}
