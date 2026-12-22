import SwiftUI

/// The signed-in app: five named places, always visible.
///
/// Before this, the app opened straight into the chat and everything else hung
/// off a clock icon, a bell, and a menu behind the user's avatar. People did
/// not find the kundli (it was reachable only from Siri and the widget) or the
/// timeline, and asked what the bell was for. A tab bar answers that with
/// words: Ask, Today, Charts, Life, You. Each screen then opens with one line
/// saying what it is, so nothing has to be explained in person.
struct MainTabView: View {
    let profile: ProfileStore

    enum Tab: String, CaseIterable, Identifiable {
        case ask, today, kundli, life, you

        var id: String { rawValue }

        /// The four places in the bar. You is not one of them: it opens as a
        /// sheet from the photo beside Ask's history and new-reading buttons.
        static let bar: [Tab] = [.ask, .today, .kundli, .life]

        var title: String {
            switch self {
            case .today: L10n.string("Today")
            case .ask: L10n.string("Ask")
            case .kundli: L10n.string("Charts")
            case .life: L10n.string("Life")
            case .you: L10n.string("You")
            }
        }

        /// The drawn mark: the tab bar, the sidebar and the tab's own title.
        var mark: SkyBody {
            switch self {
            case .today: .sun
            case .ask: .moon
            case .kundli: .jupiter
            case .life: .saturn
            case .you: .venus
            }
        }

        var symbol: String {
            switch self {
            case .today: "sun.max.fill"
            case .ask: "text.bubble.fill"
            case .kundli: "square.split.diagonal.2x2.fill"
            case .life: "point.topleft.down.to.point.bottomright.curvepath.fill"
            case .you: "person.fill"
            }
        }

        /// The fill behind the selected tab. Each place has its own colour,
        /// which is also the colour of its screen header.
        var color: Color {
            switch self {
            case .today: Theme.accent
            case .ask: Theme.ember
            case .kundli: Theme.cyan
            case .life: Theme.violet
            case .you: Theme.fg
            }
        }

        /// What the tab is for, in the tour and for VoiceOver.
        var blurb: String {
            switch self {
            case .today: L10n.string("Your morning and night readings, and alerts when a dosha or hard transit starts.")
            case .ask: L10n.string("Ask anything. Every answer is read from your real birth chart.")
            case .kundli: L10n.string("Your birth chart, and every chart read from it.")
            case .life: L10n.string("Your life in dasha periods. Pin what happened and the readings sharpen.")
            case .you: L10n.string("Tap your photo at the top of Ask: birth details, photo, and your account.")
            }
        }
    }

    @Environment(AuthStore.self) private var auth
    @Environment(\.scenePhase) private var scenePhase
    /// Regular on an iPad at full or two-thirds width: the places move from
    /// the bottom bar to a sidebar. Split View's narrow pane and Slide Over
    /// report compact and keep the phone's bar.
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var tab: Tab = .ask
    @State private var chat = ChatStore()
    @State private var daily = DailyStore()
    @State private var alerts = AlertsStore()
    @State private var inboxTab: InboxView.Tab = .daily
    /// Which main chart the Charts tab shows, and the set behind the ones
    /// the server draws. Kept here so both outlive a visit to another tab.
    @State private var chartsSelection: ChartID = .birth
    @State private var chartSets = ChartSetStore()
    /// The phone chart a profile reload was last asked for, so a reload that
    /// brings back the same chart is not asked for again.
    @State private var reloadedForChart: String?
    @State private var showTour = !WelcomeTour.seen
    @State private var notificationPrompt: NotificationPrompt.Kind?
    @State private var showYou = false
    /// Set when You is opened to add a photo; cleared when the sheet closes.
    @State private var youStartsWithPhotoPicker = false
    /// While the keyboard is up the tab bar stays where it is and the
    /// keyboard covers it, so whatever is being typed into sits directly on
    /// the keys instead of on top of the tabs.
    @State private var keyboardUp = false

    /// A sheet over the pages: the tour, the notification ask, or You. Nothing
    /// that plays once should play underneath one.
    private var isCovered: Bool { showTour || showYou || notificationPrompt != nil }

    private var unreadCount: Int { daily.unreadCount + alerts.unreadCount }
    private var usesSidebar: Bool { sizeClass == .regular }
    /// Room the bottom bar takes from the pages: none beside a sidebar, and
    /// none while the keyboard covers the bar.
    private var barClearance: CGFloat { usesSidebar || keyboardUp ? 0 : BrutTabBar.height }

    var body: some View {
        // Not a `TabView`: its bar cannot be reliably hidden from outside the
        // pages' own navigation stacks, and a system bar under a custom one
        // is worse than either. All five pages stay mounted so each keeps
        // its scroll position and loaded state; only the chosen one is
        // visible, hit-testable, and read by VoiceOver.
        ZStack(alignment: .bottom) {
            // The sidebar comes first and the pages second whichever layout
            // is showing, so turning the iPad or resizing a Split View pane
            // keeps every page mounted rather than rebuilding it.
            HStack(spacing: 0) {
            if usesSidebar {
                BrutSidebar(
                    selection: $tab,
                    details: profile.details,
                    badge: { $0 == .today ? unreadCount : 0 },
                    onYou: { showYou = true }
                )
            }
            ZStack {
                ForEach(Tab.bar) { page in
                    let selected = tab == page
                    content(for: page)
                        .opacity(selected ? 1 : 0)
                        .allowsHitTesting(selected)
                        .accessibilityHidden(!selected)
                        .environment(\.pageIsShowing, selected && !isCovered)
                        .zIndex(selected ? 1 : 0)
                }
            }
            // The pages keep clear of the bar only while it can be seen; with
            // the keyboard up they end at the keyboard. Handed down rather
            // than set here as an inset: each page has its own navigation
            // stack, and an inset from outside one does not reach inside it.
            .environment(\.tabBarClearance, barClearance)
            .environment(\.accountDetails, profile.details)
            // Lets any page (or a sheet it opens) jump to another tab, or
            // carry a question over to Ask, without threading closures.
            .environment(\.navigator, SancharaNavigator(
                ask: { question, send in ask(question, send: send) },
                askAboutMatch: { personId, name, question in
                    tab = .ask
                    if ConsentStore.shared.state == .accepted {
                        chat.startMatch(personId: personId, name: name, question: question)
                    } else {
                        chat.newReading()
                        chat.input = question
                    }
                },
                open: { page in
                    if page == .you {
                        showYou = true
                    } else {
                        withAnimation(Theme.snap) { tab = page }
                    }
                },
                addPhoto: {
                    youStartsWithPhotoPicker = true
                    showYou = true
                }
            ))
            }

            // Its own layer, pinned to the bottom of the screen: the keyboard
            // slides over it rather than pushing it up. It also fades, for
            // the short bar a hardware keyboard shows, which would not cover it.
            if !usesSidebar {
                BrutTabBar(selection: $tab, badge: { $0 == .today ? unreadCount : 0 })
                    .opacity(keyboardUp ? 0 : 1)
                    .allowsHitTesting(!keyboardUp)
                    .accessibilityHidden(keyboardUp)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(Theme.motion(.easeOut(duration: 0.25))) { keyboardUp = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(Theme.motion(.easeOut(duration: 0.25))) { keyboardUp = false }
        }
        .tint(Theme.fg)
        .sheet(isPresented: $showYou, onDismiss: { youStartsWithPhotoPicker = false }) {
            ProfileView(profile: profile, startWithPhotoPicker: youStartsWithPhotoPicker)
        }
        .sheet(isPresented: $showTour, onDismiss: {
            // After the tour, never on top of it: one sheet at a time.
            Task { notificationPrompt = await NotificationPrompt.due() }
        }) {
            WelcomeTourView { showTour = false }
        }
        .sheet(item: Binding(
            get: { notificationPrompt.map(PromptItem.init) },
            set: { notificationPrompt = $0?.kind }
        )) { item in
            NotificationPromptView(kind: item.kind) { notificationPrompt = nil }
        }
        .task {
            await daily.load()
            await alerts.load()
            // Asked here rather than at launch: by this point the user has a
            // chart, so "we'll tell you when a dosha starts" means something.
            // Our own screen asks first (NotificationPrompt); Apple's alert
            // only follows a tap on Turn on.
            await PushStore.shared.registerIfAllowed()
            await PushStore.shared.register()
            if !showTour { notificationPrompt = await NotificationPrompt.due() }
        }
        .task {
            // For the period widget: it draws from the cache, and the cache is
            // only written when a timeline arrives. Fetching once here means
            // the widget fills in without the timeline ever being opened.
            await TimelineStore.warmCache()
        }
        .onAppear {
            // A widget tap on a cold launch sets the destination before this
            // view exists, so `onChange` below never fires for it.
            // Someone new sees their chart first; Ask opens with the AI notice.
            openOnChart(if: ConsentStore.shared.state)
            // A Siri or Control Center destination waits in storage until
            // someone takes it: take it now, not at the next foreground. The
            // take empties the storage, so the foreground drain finds nothing.
            DeepLink.shared.drain()
            handle(DeepLink.shared.pending)
            // Same for a notification tap that launched the app.
            openPushed(PushStore.shared.pending)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            DeepLink.shared.drain()
            // Back from Settings with notifications turned on: register now
            // rather than on the next launch.
            Task {
                await PushStore.shared.registerIfAllowed()
                await PushStore.shared.register()
            }
        }
        .onChange(of: ConsentStore.shared.state) { old, new in
            if old == .checking { openOnChart(if: new) }
        }
        .onChange(of: DeepLink.shared.pending) { _, destination in
            handle(destination)
        }
        .onChange(of: PushStore.shared.pending) { _, tapped in
            openPushed(tapped)
        }
        .onReceive(NotificationCenter.default.publisher(for: WelcomeTour.didReset)) { _ in
            showTour = true
        }
    }

    private func openOnChart(if consent: ConsentStore.State) {
        guard consent == .needed, tab == .ask else { return }
        tab = .kundli
    }

    /// Opens the reading or alert a notification pointed at, on Today.
    private func openPushed(_ tapped: TappedNotification?) {
        guard let tapped else { return }
        PushStore.shared.pending = nil
        Task {
            switch tapped.kind {
            case .daily:
                inboxTab = .daily
                await daily.open(id: tapped.id)
            case .alert:
                inboxTab = .alerts
                await alerts.open(id: tapped.id)
            }
            tab = .today
        }
    }

    @ViewBuilder
    private func content(for page: Tab) -> some View {
        switch page {
        case .today:
            InboxView(daily: daily, alerts: alerts, tab: $inboxTab, onAsk: ask, embedded: true)
        case .ask:
            ConsentGate(onNotNow: { withAnimation(Theme.snap) { tab = .kundli } }, onYou: { showYou = true }) {
                ChatView(profile: profile, chat: chat)
            }
        case .kundli:
            kundli
        case .life:
            TimelineView(embedded: true)
        case .you:
            // A sheet, from the photo in Ask's header; never a page.
            EmptyView()
        }
    }

    /// The kundli needs a chart. Until one has loaded (first launch offline,
    /// say) the tab explains itself rather than showing nothing.
    @ViewBuilder
    private var kundli: some View {
        if let details = profile.details, let chart = profile.chart {
            KundliView(details: details, chart: chart, embedded: true, store: chartSets, selection: $chartsSelection)
                // Every page stays mounted, so this runs at launch and again
                // when the chart changes. KundliView tries again when it is shown.
                .task(id: KundliReveal.key(for: chart)) {
                    // Without a birth time nothing here needs the set.
                    if MainChart.needsSet(chart: chart) { await chartSets.load(for: chart) }
                }
                // The server recomputed a stale chart: fetch the newer one
                // once. It then finds its set already in the store.
                .onChange(of: chartSets.chartIsOutOfDate) { _, outOfDate in
                    let key = KundliReveal.key(for: chart)
                    guard outOfDate, reloadedForChart != key else { return }
                    reloadedForChart = key
                    Task { await profile.load() }
                }
        } else {
            NavigationStack {
                ZStack {
                    Atmosphere(mood: .dusk)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            TabTitle(L10n.string("Charts"), mark: .jupiter) {
                                ProfileAvatarButton()
                            }
                            BrutEmptyState(
                                title: L10n.string("Loading your chart"),
                                message: L10n.string("Your kundli draws from the chart we computed at sign-up. If this stays empty, check your connection and pull down or tap Try again."),
                                systemImage: "square.split.diagonal.2x2"
                            )
                            SancharaSecondaryButton(title: L10n.string("Try again")) {
                                Task { await profile.load() }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                    }
                    .refreshable { await profile.load() }
                }
                .clearsTabBar()
                .toolbar(.hidden, for: .navigationBar)
            }
        }
    }

    /// Sends a question from another tab into a fresh reading.
    private func ask(_ question: String) {
        ask(question, send: true)
    }

    /// Carries a question to the Ask tab in a fresh reading: sent at once,
    /// or left in the composer for the person to edit and send.
    private func ask(_ question: String, send: Bool) {
        tab = .ask
        chat.newReading()
        // Before the AI notice is agreed to, the question waits in the composer.
        if send, ConsentStore.shared.state == .accepted {
            chat.send(question)
        } else {
            chat.input = question
        }
    }

    private func handle(_ destination: DeepLink.Destination?) {
        guard let destination else { return }
        DeepLink.shared.pending = nil
        switch destination {
        case .kundli:
            chartsSelection = .birth
            tab = .kundli
        case .timeline:
            tab = .life
        case .ask(let question):
            // The question Siri declined to answer, asked here for real.
            tab = .ask
            chat.newReading()
            if ConsentStore.shared.state == .accepted {
                chat.send(question, forceServer: true)
            } else {
                chat.input = question
            }
        }
    }
}

// MARK: - The bar

/// A floating capsule of five places, the selected one filled in its own
/// colour. Labels are always shown: an icon alone is the thing people could
/// not read.
///
/// Placed with `safeAreaInset`, so every page's content stops above it and
/// nothing is hidden behind the bar; the pages' colour fields still run
/// underneath, which is what lets it read as floating.
// MARK: - Navigation between tabs

/// Moves between tabs from inside one: "Ask Astrya about my 7th house"
/// from a kundli sheet, "Go to You" from an empty timeline. Handed down
/// through the environment by `MainTabView`; outside it (a preview, a test)
/// every action does nothing.
struct SancharaNavigator {
    /// Opens Ask in a fresh reading with `question` — sent when `send` is
    /// true, otherwise waiting in the composer.
    var ask: (_ question: String, _ send: Bool) -> Void = { _, _ in }
    /// Opens Ask in a match reading with a saved person and sends `question`.
    var askAboutMatch: (_ personId: String, _ name: String, _ question: String) -> Void = { _, _, _ in }
    /// Switches to another tab.
    var open: (MainTabView.Tab) -> Void = { _ in }
    /// Opens You with the photo picker already showing.
    var addPhoto: () -> Void = {}
}

private struct NavigatorKey: EnvironmentKey {
    static let defaultValue = SancharaNavigator()
}

extension EnvironmentValues {
    var navigator: SancharaNavigator {
        get { self[NavigatorKey.self] }
        set { self[NavigatorKey.self] = newValue }
    }
}

// MARK: - Clearance

private struct TabBarClearanceKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// How much of the bottom edge the floating tab bar covers right now:
    /// its height, or zero while the keyboard is up.
    var tabBarClearance: CGFloat {
        get { self[TabBarClearanceKey.self] }
        set { self[TabBarClearanceKey.self] = newValue }
    }
}

extension View {
    /// Keeps a tab page's content clear of the floating tab bar. Apply it
    /// inside the page's `NavigationStack`, to the screen's root. `active`
    /// is false when the same screen is shown as a sheet, which sits above
    /// the bar and must not leave room for it.
    func clearsTabBar(active: Bool = true) -> some View {
        modifier(TabBarClearance(active: active))
    }
}

private struct TabBarClearance: ViewModifier {
    let active: Bool
    @Environment(\.tabBarClearance) private var clearance

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: active ? clearance : 0)
        }
    }
}

struct BrutTabBar: View {
    /// The 52pt items, 5pt of capsule padding either side, and the 10pt gap
    /// above the bar. The pages reserve exactly this much while it shows.
    static let height: CGFloat = 52 + 5 * 2 + 10 + 2

    @Binding var selection: MainTabView.Tab
    var badge: (MainTabView.Tab) -> Int = { _ in 0 }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(MainTabView.Tab.bar) { tab in
                let selected = selection == tab
                let count = badge(tab)
                Button {
                    withAnimation(Theme.snap) { selection = tab }
                } label: {
                    VStack(spacing: 3) {
                        NeonMark(tab: tab, selected: selected, size: 24)
                            .overlay(alignment: .topTrailing) {
                                if count > 0 {
                                    Text(count > 9 ? "9+" : "\(count)")
                                        .font(.scaled(size: 9, weight: .bold).monospacedDigit())
                                        .foregroundStyle(Theme.ink)
                                        .padding(.horizontal, 4)
                                        .frame(minWidth: 15, minHeight: 15)
                                        .background(Capsule().fill(Theme.accent))
                                        .overlay(Capsule().stroke(Theme.surface, lineWidth: 2))
                                        .offset(x: 11, y: -6)
                                        .accessibilityHidden(true)
                                }
                            }
                        Text(tab.title)
                            .font(.scaled(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 2)
                    .foregroundStyle(selected ? tab.color : Theme.muted)
                    .neonText(selected ? tab.color : nil)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if selected { NeonCapsule(color: tab.color) }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(count > 0 ? L10n.string("\(tab.title), \(count) unread") : tab.title)
                .accessibilityHint(tab.blurb)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(5)
        .background {
            Capsule().fill(Theme.surface.opacity(0.92))
            Capsule().strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 2)
        .frame(height: Self.height, alignment: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }
}

// MARK: - The sidebar (iPad)

/// The bar's places stood on end, for a screen wide enough to keep them in
/// view beside the page: the wordmark, the four places with their labels and
/// the same fills, and You pinned at the foot instead of hidden behind Ask's
/// photo.
struct BrutSidebar: View {
    static let width: CGFloat = 236

    @Binding var selection: MainTabView.Tab
    let details: BirthProfileDetails?
    var badge: (MainTabView.Tab) -> Int = { _ in 0 }
    var onYou: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("Logo")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 92)
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 14)
                .padding(.top, 20)
                .padding(.bottom, 28)
                .accessibilityLabel("Astrya")
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 6) {
                ForEach(MainTabView.Tab.bar) { tab in
                    row(tab)
                }
            }

            Spacer(minLength: 24)

            Rectangle()
                .fill(Theme.line)
                .frame(height: Theme.lineWidth)
                .padding(.bottom, 12)
            youRow
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
        .frame(width: Self.width, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            Theme.surface.opacity(0.92).ignoresSafeArea()
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Theme.line)
                .frame(width: Theme.lineWidth)
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }

    private func row(_ tab: MainTabView.Tab) -> some View {
        let selected = selection == tab
        let count = badge(tab)
        return Button {
            withAnimation(Theme.snap) { selection = tab }
        } label: {
            HStack(spacing: 12) {
                NeonMark(tab: tab, selected: selected, size: 26)
                Text(tab.title)
                    .font(.scaled(size: 16, weight: .semibold))
                    .neonText(selected ? tab.color : nil)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                if count > 0 {
                    Text(count > 9 ? "9+" : "\(count)")
                        .font(.scaled(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(Theme.accent))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(selected ? tab.color : Theme.muted)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background {
                if selected { NeonCapsule(color: tab.color) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(count > 0 ? L10n.string("\(tab.title), \(count) unread") : tab.title)
        .accessibilityHint(tab.blurb)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var youRow: some View {
        Button(action: onYou) {
            HStack(spacing: 12) {
                AvatarBadge(details: details, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(MainTabView.Tab.you.title)
                        .font(.scaled(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                    if let name = details?.firstName, !name.isEmpty {
                        Text(name)
                            .font(.scaled(size: 13, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("You")
        .accessibilityHint("Birth details, photo, and your account")
    }
}

// MARK: - Neon

/// A tab's mark, lit when chosen: full colour with a halo in the tab's
/// colour, like a sign switched on. The others stay unlit, dimmed and
/// greyed, so the lit one is told apart by light as well as hue.
struct NeonMark: View {
    let tab: MainTabView.Tab
    let selected: Bool
    var size: CGFloat = 24

    var body: some View {
        SkyMark(tab.mark, size: size)
            .saturation(selected ? 1 : 0.15)
            .opacity(selected ? 1 : 0.55)
            .shadow(color: selected ? tab.color.opacity(0.9) : .clear, radius: 3)
            .shadow(color: selected ? tab.color.opacity(0.55) : .clear, radius: 9)
            .animation(Theme.snap, value: selected)
    }
}

/// The chosen tab's outline: a thin tube of light around a dark capsule.
struct NeonCapsule: View {
    let color: Color

    var body: some View {
        Capsule()
            .fill(color.opacity(0.10))
            .overlay(Capsule().strokeBorder(color, lineWidth: 1.5))
            .shadow(color: color.opacity(0.75), radius: 6)
            .shadow(color: color.opacity(0.35), radius: 14)
    }
}

extension View {
    /// A soft glow behind text in `color`; nil leaves the text unlit.
    func neonText(_ color: Color?) -> some View {
        shadow(color: (color ?? .clear).opacity(0.8), radius: 4)
    }
}
