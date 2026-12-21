import SwiftUI

/// The reading screen — the "Ask" tab, and the native counterpart of
/// `components/Chat.tsx`.
///
/// The store is owned by `MainTabView` so that the Today tab can send a
/// question into a fresh reading and the tab bar can switch here to show it.
struct ChatView: View {
    let profile: ProfileStore
    let chat: ChatStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var suggestions = SuggestionEngine()
    @State private var showHistory = false
    @FocusState private var inputFocused: Bool
    /// Whether the reader is at (or within a few lines of) the latest text.
    @State private var isNearBottom = true
    /// Raw scroll geometry. A reference type on purpose: it changes on every
    /// scrolled frame and must not invalidate the view when it does.
    @State private var scrollMetrics = TranscriptScrollMetrics()

    var body: some View {
        NavigationStack {
            ZStack {
                Atmosphere(mood: .ember)

                VStack(spacing: 0) {
                    header
                    if chat.messages.isEmpty {
                        openingScreen
                    } else {
                        transcript
                        suggestionChips
                        composer
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 12)
                    }
                }
            }
            .clearsTabBar()
            // A header of our own rather than the system toolbar, which on
            // iOS 26 wraps each button in a glass bubble of its own.
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(Theme.fg)
        .sheet(isPresented: $showHistory) {
            HistoryView(chat: chat)
        }
        .task {
            suggestions.showStarters(for: chat.mode)
            chat.chart = profile.chart
            await chat.start()
        }
        .onChange(of: profile.chart) { _, chart in
            chat.chart = chart
        }
        .onChange(of: chat.isStreaming) { _, streaming in
            guard !streaming else { return }
            if let last = chat.messages.last, last.role == .assistant, !last.content.isEmpty {
                suggestions.refresh(after: last.content, mode: chat.mode)
            }
        }
        .onChange(of: chat.mode) { _, mode in
            if chat.messages.isEmpty { suggestions.showStarters(for: mode) }
        }
        .onChange(of: chat.messages.isEmpty) { _, empty in
            // A new reading started from anywhere (toolbar, history, another
            // tab) brings the starters back.
            if empty { suggestions.showStarters(for: chat.mode) }
        }
    }

    // MARK: - Screens

    private var openingScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                hero

                modeRow

                composer

                if suggestions.isThinking {
                    ShimmerText(L10n.string("Thinking of what to ask…"), active: !reduceMotion)
                } else if !suggestions.suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Try asking").eyebrow()
                            .padding(.bottom, 4)
                        ForEach(Array(suggestions.suggestions.enumerated()), id: \.element) { index, question in
                            if index > 0 { BrutDivider() }
                            Button {
                                suggestions.clear()
                                chat.send(question)
                            } label: {
                                HStack(spacing: 12) {
                                    Text(question)
                                        .font(.brutBody(16))
                                        .foregroundStyle(Theme.fg)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 8)
                                    Image(systemName: "arrow.up.right")
                                        .font(.scaled(size: 13, weight: .semibold))
                                        .foregroundStyle(Theme.accent)
                                        .accessibilityHidden(true)
                                }
                                .padding(.vertical, 14)
                                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Asks this question")
                        }
                    }
                }

                if !chat.conversations.isEmpty {
                    recentReadings
                }

                SponsorCardView(placement: "ask_ios")
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 36)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .mask(EdgeFade())
    }

    /// The last three readings, newest first, so picking one back up is one
    /// tap from the opening screen. The rest are behind See all.
    private var recentReadings: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent").eyebrow()
                Spacer(minLength: 8)
                if chat.conversations.count > 3 {
                    Button("See all") { showHistory = true }
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            ForEach(Array(chat.conversations.prefix(3).enumerated()), id: \.element.id) { index, conversation in
                if index > 0 { BrutDivider() }
                Button {
                    Task { await chat.open(conversation) }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(conversation.title ?? L10n.string("Reading"))
                                .font(.brutBody(16))
                                .foregroundStyle(Theme.fg)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(conversation.createdAt.formatted(L10n.relativeStyle(presentation: .named)))
                                .font(.brutBody(12))
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.scaled(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens this reading")
            }
        }
    }

    /// One large phrase, a line saying what the screen is for, and an orbit
    /// in the empty space above them — never behind the words.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ask").eyebrow()
            greeting.headlineArrow()
                .brutHeading(40)
                .fixedSize(horizontal: false, vertical: true)
            Text("Ask about work, love, money, a decision, a year. Every answer is read from your real birth chart, not your Sun sign.")
                .font(.brutBody(15))
                .foregroundStyle(Theme.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 92)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            OrbitDecoration(color: Theme.fg.opacity(0.3))
                .frame(width: 170, height: 120)
                .offset(x: 18, y: -18)
        }
        .accessibilityElement(children: .combine)
        // Spelled out so the arrow glyph is not read aloud.
        .accessibilityLabel(heroSpoken)
    }

    private var heroSpoken: String {
        let name = profile.details?.firstName ?? ""
        let title = name.isEmpty ? L10n.string("Read your stars.") : L10n.string("Read your stars, \(name).")
        return L10n.string("Ask. \(title) Ask about work, love, money, a decision, a year. Every answer is read from your real birth chart, not your Sun sign.")
    }

    private var greeting: Text {
        if let firstName = profile.details?.firstName, !firstName.isEmpty {
            return Text("Read your stars,\n") + Text(firstName).foregroundStyle(Theme.accent)
        }
        return Text("Read your stars.")
    }

    /// Clears the transcript for a fresh reading. The previous one stays
    /// saved and is one tap away under Past readings.
    private func startNewReading() {
        chat.newReading()
        suggestions.showStarters(for: chat.mode)
    }

    /// The three modes, each named and explained. On the opening screen there
    /// is room to say what they are; in the composer the same choice is a menu.
    private var modeRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Three across fits every language at ordinary sizes; at the
            // accessibility sizes they stack so no name is cut short.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ForEach(ChatMode.allCases) { mode in
                    BrutChip(text: mode.label, active: chat.mode == mode, color: mode.dot) {
                        chat.mode = mode
                    }
                    // Three across at 375 pt; "अंक ज्योतिष" and "અંકશાસ્ત્ર" run longer than "Vedic".
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel(L10n.string("\(mode.label) mode. \(mode.blurb)"))
                    .accessibilityAddTraits(chat.mode == mode ? .isSelected : [])
                }
            }
            Text(chat.mode.blurb)
                .font(.brutMono(11, weight: .regular))
                .foregroundStyle(Theme.muted)
        }
    }

    // MARK: - Transcript

    /// The transcript follows the reading only while the reader is already at
    /// the bottom; a reader who has scrolled away gets a button back to the
    /// latest text instead of being dragged there.
    ///
    /// A plain VStack, not a lazy one. Rows vary from one line to a drawn
    /// chart, so a lazy stack's estimated heights were wrong: jumping to the
    /// end landed on empty space, and rows measured late while scrolling up
    /// shifted the page under the reader's finger. A reading is tens of rows,
    /// so measuring them all is cheap and every jump lands where it aims.
    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(Array(chat.messages.enumerated()), id: \.element.id) { index, message in
                        row(for: message, isLast: index == chat.messages.count - 1)
                            .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
                            .id(message.id)
                    }
                    Color.clear.frame(height: 1).id(Self.bottomAnchor)
                }
                .padding(.horizontal, 16)
                // Both edges clear the fade, so at rest nothing is dimmed.
                .padding(.top, 24)
                // Room under the last line so it clears the chips and composer.
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: TranscriptContentBottomKey.self,
                            value: geo.frame(in: .named(Self.transcriptSpace)).maxY
                        )
                    }
                )
            }
            .coordinateSpace(name: Self.transcriptSpace)
            .modifier(OpensAtBottom())
            .modifier(TracksNearBottom(isNearBottom: $isNearBottom))
            .scrollDismissesKeyboard(.interactively)
            // Text scrolls out under the toolbar and into the composer; fade
            // it at both edges so no line is ever sliced in half.
            .mask(EdgeFade())
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: TranscriptViewportKey.self, value: geo.size.height)
                }
            )
            .onPreferenceChange(TranscriptContentBottomKey.self) { bottom in
                scrollMetrics.contentBottom = bottom
                updateNearBottom()
            }
            .onPreferenceChange(TranscriptViewportKey.self) { height in
                scrollMetrics.viewportHeight = height
                updateNearBottom()
            }
            .overlay(alignment: .bottom) {
                if !isNearBottom {
                    Button {
                        withAnimation(Theme.motion(.easeOut(duration: 0.25))) {
                            proxy.scrollTo(Self.bottomAnchor, anchor: .bottom)
                        }
                    } label: {
                        Label("Jump to latest", systemImage: "arrow.down")
                            .font(.scaled(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Theme.fg))
                            .frame(minHeight: 44)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 10)
                    .transition(.opacity)
                }
            }
            .animation(Theme.motion(.easeInOut(duration: 0.2)), value: isNearBottom)
            .onChange(of: chat.messages.count) { _, _ in
                // A new turn, which the reader either sent or asked for.
                // Wait one pass so the new rows are laid out before jumping.
                Task { @MainActor in
                    await Task.yield()
                    proxy.scrollTo(Self.bottomAnchor, anchor: .bottom)
                }
            }
            .onChange(of: chat.messages.last?.content.count ?? 0) { _, _ in
                // Keep the words arriving in view, but only for a reader who
                // is following along; scrolling up more than a few lines
                // stops it, and "Jump to latest" brings them back.
                guard chat.isStreaming, isNearBottom else { return }
                proxy.scrollTo(Self.bottomAnchor, anchor: .bottom)
            }
            .onChange(of: chat.isStreaming) { _, streaming in
                // When the reading finishes the chips appear under it and the
                // transcript shortens; settle on the end once, if they were
                // following along.
                guard !streaming, isNearBottom else { return }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    proxy.scrollTo(Self.bottomAnchor, anchor: .bottom)
                }
            }
        }
    }

    /// Flips the published flag only when it changes, so scrolling does not
    /// re-render the transcript on every frame.
    private func updateNearBottom() {
        // iOS 18 and later read the scroll view itself (`TracksNearBottom`).
        guard #unavailable(iOS 18.0) else { return }
        let distance = scrollMetrics.contentBottom - scrollMetrics.viewportHeight
        let near = distance < 80
        if near != isNearBottom { isNearBottom = near }
    }

    @ViewBuilder
    private func row(for message: ChatMessage, isLast: Bool) -> some View {
        switch message.role {
        case .user:
            Text(message.content)
                .font(.brutBody(15))
                .foregroundStyle(Theme.fg)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .brutCard(fill: Theme.fg.opacity(0.06), radius: 22)
                .frame(maxWidth: 300, alignment: .trailing)
                .accessibilityLabel(L10n.string("You asked: \(message.content)"))
        case .assistant:
            // The kundli that turned while the answer was being read settles
            // into a seal above it, lit on the houses the answer talks about.
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    if message.content.isEmpty {
                        ChartReadingLoader(active: !reduceMotion, size: 24)
                        ShimmerText(L10n.string("Reading your chart…"), active: !reduceMotion)
                    } else {
                        let houses = ReadingHouses.mentioned(in: message.content)
                        ChartReadingLoader(
                            active: false,
                            size: 24,
                            lit: houses.isEmpty ? [1] : houses,
                            tint: message.source == .onDevice ? Theme.muted : Theme.accent
                        )
                        Text(sealLabel(houses))
                            .font(.brutMono(10, weight: .semibold))
                            .textCase(.uppercase)
                            .tracking(1.1)
                            .foregroundStyle(Theme.muted)
                    }
                }
                if !message.content.isEmpty {
                    MarkdownText(markdown: message.content)
                    if isLast && chat.isStreaming {
                        StreamingCaret(active: !reduceMotion)
                    }
                    if message.source == .onDevice {
                        onDeviceFooter(isLast: isLast)
                    }
                    if message.failed, isLast, !chat.isStreaming {
                        Button("Try again") { chat.tryAgain() }
                            .buttonStyle(BrutButtonStyle(kind: .secondary))
                            .frame(minHeight: 44)
                    }
                    // Only the newest reply's card can still be answered.
                    if let card = message.card, isLast, !chat.isStreaming {
                        MatchCardView(
                            card: card,
                            onMatched: { person, question in chat.confirmMatch(with: person, question: question) },
                            onDismiss: { chat.dismissCard(on: message.id) }
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Read from houses 10 · 12", or the whole chart when none is named.
    private func sealLabel(_ houses: [Int]) -> String {
        switch houses.count {
        case 0: L10n.string("Read from your chart")
        case 1: L10n.string("Read from house \(houses[0])")
        default: L10n.string("Read from houses \(houses.map(String.init).joined(separator: " · "))")
        }
    }

    /// Marks an answer the phone wrote, and offers the full reading instead.
    ///
    /// Two things have to be said here and neither is optional. The disclosure
    /// is required — `generative-ai.md › Transparency`, "Clearly identify when
    /// and where you use AI" — and the escape hatch is what makes routing
    /// acceptable at all: if the router guesses wrong about a question, one tap
    /// undoes it (`generative-ai.md › Outputs`, "Make it easy for people to
    /// refine or revert generated results").
    @ViewBuilder
    private func onDeviceFooter(isLast: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Read from your chart on this device", systemImage: "iphone")
                .font(.brutMono(10, weight: .regular))
                .foregroundStyle(Theme.muted)
                .labelStyle(.titleAndIcon)

            if isLast && !chat.isStreaming {
                Button("Ask for a full reading") { chat.expandLastAnswer() }
                    .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// Suggested next questions. Generated on-device by Apple Intelligence
    /// after each reading, with written starters where that is unavailable.
    @ViewBuilder
    private var suggestionChips: some View {
        if suggestions.isThinking {
            HStack {
                ShimmerText(L10n.string("Thinking of what to ask next…"), active: !reduceMotion)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
        } else if !suggestions.suggestions.isEmpty, !chat.isStreaming {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(suggestions.suggestions, id: \.self) { question in
                        BrutChip(text: question) {
                            suggestions.clear()
                            chat.send(question)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            // A fade at the trailing edge says the row scrolls, where a chip
            // sliced off by the screen edge only looked broken.
            .mask(
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 28)
                }
            )
            .padding(.bottom, 8)
        }
    }

    // MARK: - Composer

    private var composer: some View {
        @Bindable var chat = chat
        let canSend = !chat.isStreaming && !chat.input.trimmingCharacters(in: .whitespaces).isEmpty

        return VStack(spacing: 8) {
            if let error = chat.errorMessage {
                BrutNotice(text: error)
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField("", text: $chat.input, prompt: Text(chat.match.map { L10n.string("Ask about you and \($0.name)…") } ?? L10n.string("Ask Astrya…")).foregroundStyle(Theme.muted), axis: .vertical)
                    .lineLimit(1...5)
                    .font(.brutBody(15))
                    .foregroundStyle(Theme.fg)
                    .textInputAutocapitalization(.sentences)
                    .focused($inputFocused)
                    .submitLabel(.send)
                    .onSubmit { chat.sendCurrentInput() }
                    .padding(.vertical, 10)
                    // As tall as the button, so one line sits centred on it.
                    .frame(minHeight: 40)

                CircleButton(systemImage: "arrow.up", label: L10n.string("Send"), fill: .accent, size: 40) {
                    inputFocused = false
                    chat.sendCurrentInput()
                }
                .disabled(!canSend)
                .opacity(canSend ? 1 : 0.35)
            }
            // Concentric: the same 6 pt inset on every side of the button, and
            // the pill's radius is the button's (20) plus that inset.
            .padding(.leading, 18)
            .padding([.vertical, .trailing], 6)
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Theme.fg.opacity(0.04))
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
            }

            HStack(spacing: 8) {
                modeMenu
                BrutChip(text: L10n.string("Deep"), active: chat.deep, color: Theme.fg) {
                    chat.deep.toggle()
                }
                .lineLimit(1)
                .accessibilityLabel(chat.deep ? L10n.string("Deep reading on") : L10n.string("Deep reading off"))
                .accessibilityHint("A bigger model and a longer answer")
                Spacer(minLength: 0)
                // Always the same two lines, so the row looks the same in every
                // mode instead of wrapping wherever the mode name leaves room.
                Text("Guidance, not\nprofessional advice.")
                    .font(.brutMono(9, weight: .regular))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    // Its ideal width in English; Hindi and Gujarati run longer,
                    // so there it shrinks a little rather than pushing the row
                    // past the screen.
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(L10n.string("Guidance, not professional advice."))
            }
        }
    }

    /// The mode, as a labelled menu with one line per option.
    private var modeMenu: some View {
        Menu {
            ForEach(ChatMode.allCases) { mode in
                Button {
                    chat.mode = mode
                } label: {
                    Label {
                        Text(mode.label)
                        Text(mode.blurb)
                    } icon: {
                        Image(systemName: chat.mode == mode ? "checkmark.circle.fill" : "circle")
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Text(chat.mode.label)
                    .font(.scaled(size: 13, weight: .medium))
                    .foregroundStyle(Theme.fg)
                Image(systemName: "chevron.down")
                    .font(.scaled(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            // One line in every mode: "Numerology" wrapped at 375pt.
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background {
                Capsule().fill(Theme.fg.opacity(0.04))
                Capsule().strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
            }
            // A taller hit area than the capsule shows.
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(L10n.string("Reading mode: \(chat.mode.label). \(chat.mode.blurb). Opens a list of modes."))
    }

    // MARK: - Header

    /// Left: the way out of a conversation (back to the Ask screen, which
    /// keeps the reading in Past readings), or the wordmark when there is no
    /// conversation to leave. Right: past readings and a new one, together.
    private var header: some View {
        HStack(spacing: 12) {
            if chat.messages.isEmpty {
                HStack(spacing: 10) {
                    SkyMark(.moon, size: 30)
                    Text("Ask")
                        .brutHeading(28)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L10n.string("Ask"))
                .accessibilityAddTraits(.isHeader)
            } else {
                CircleButton(systemImage: "chevron.left", label: L10n.string("Back to Ask"), size: 40) {
                    startNewReading()
                }
                .accessibilityHint("Leaves this reading. It stays in Past readings.")
                HStack(spacing: 7) {
                    // A match reading names who it is about instead of the mode.
                    Text(chat.match.map { L10n.string("You & \($0.name)") } ?? chat.mode.label)
                        .font(.scaled(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                    if chat.deep {
                        BrutTag(text: L10n.string("Deep"), fill: Theme.fg, textColor: Theme.ink)
                    }
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }

            Spacer(minLength: 8)

            HeaderActions(
                onHistory: { showHistory = true },
                onNew: chat.messages.isEmpty ? nil : { startNewReading() }
            )
            // You lives here rather than in the tab bar, as on every tab.
            ProfileAvatarButton()
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }

    private static let bottomAnchor = "sanchara-transcript-bottom"
    private static let transcriptSpace = "sanchara-transcript"
}

// MARK: - Scroll tracking

/// Scroll geometry that changes every frame. Kept off SwiftUI state so that
/// reading it never re-renders the transcript; only the derived "near the
/// bottom" flag is published, and only when it flips.
final class TranscriptScrollMetrics {
    var contentBottom: CGFloat = 0
    var viewportHeight: CGFloat = 0
}

/// Opens a reading at its latest line. On iOS 18 and later the bottom anchor
/// is used only for that first position: anchoring size changes too made
/// growing text push the page up under a reader who had scrolled back.
/// Following the stream is done by hand in `transcript` instead.
private struct OpensAtBottom: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.defaultScrollAnchor(.bottom, for: .initialOffset)
        } else {
            content.defaultScrollAnchor(.bottom)
        }
    }
}

/// Whether the reader is within a few lines of the end, read from the scroll
/// view's own geometry. Measuring the content from inside it (the iOS 17
/// path) was not updated while scrolling on newer systems, so the transcript
/// thought the reader was always at the bottom: it dragged them down when an
/// answer arrived and never offered "Jump to latest".
private struct TracksNearBottom: ViewModifier {
    @Binding var isNearBottom: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentSize.height - geo.visibleRect.maxY < 80
            } action: { _, near in
                if near != isNearBottom { isNearBottom = near }
            }
        } else {
            content
        }
    }
}

/// A mask that is opaque except for a short fade at the top and bottom, so
/// scrolled text dissolves at an edge instead of being cut off at it.
private struct EdgeFade: View {
    var top: CGFloat = 18
    var bottom: CGFloat = 28

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: top)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: bottom)
        }
    }
}

private struct TranscriptContentBottomKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct TranscriptViewportKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// MARK: - Motion

/// `animate-shimmer` — the "Reading your chart…" placeholder.
///
/// Driven by a `TimelineView` rather than `withAnimation(.repeatForever)`.
/// A repeating animation started in `onAppear` is a transaction that leaks
/// into every later layout change in the same hierarchy; inside a streaming
/// transcript that meant each arriving chunk was laid out with an eased,
/// repeating animation, which read as the text juddering.
struct ShimmerText: View {
    let text: String
    var active: Bool

    init(_ text: String, active: Bool) {
        self.text = text
        self.active = active
    }

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 1.1)) { context in
            let phase = Int(context.date.timeIntervalSinceReferenceDate / 1.1)
            let dim = active && phase.isMultiple(of: 2)
            Text(text)
                .font(.brutMono(12, weight: .regular))
                .foregroundStyle(Theme.muted)
                .opacity(dim ? 0.4 : 1)
                .animation(active ? .easeInOut(duration: 1.0) : nil, value: dim)
        }
    }
}

/// Shown beside "Reading your chart…" until the first words arrive: a small
/// kundli whose houses light up one at a time, anticlockwise from the lagna —
/// the order a chart is read in. Time-driven for the same reason as
/// `ShimmerText`.
///
/// Still, it is the seal at the top of an answer: the houses in `lit` stay
/// lit, so the chart that was being read settles on what the answer used.
/// Under Reduce Motion the loader holds still the same way.
struct ChartReadingLoader: View {
    var active: Bool
    var size: CGFloat = 28
    var lit: [Int] = [1]
    var tint: Color = Theme.accent

    /// Seconds each house stays lit before handing on to the next.
    private static let step: Double = 0.18

    var body: some View {
        SwiftUI.TimelineView(.animation(paused: !active)) { context in
            let t = context.date.timeIntervalSinceReferenceDate / Self.step
            Canvas { canvas, canvasSize in
                let rect = CGRect(origin: .zero, size: canvasSize).insetBy(dx: 0.5, dy: 0.5)
                for house in 1...12 {
                    let glow = active ? Self.glow(house: house, at: t) : (lit.contains(house) ? 1 : 0)
                    guard glow > 0.01 else { continue }
                    canvas.fill(
                        KundliGeometry.path(house: house, in: rect),
                        with: .color(tint.opacity(0.85 * glow))
                    )
                }
                canvas.stroke(Self.outline(in: rect), with: .color(Theme.chartLine), lineWidth: Theme.lineWidth)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// 1 for the house being read now, fading over the next few steps so a
    /// short trail follows it round the chart.
    private static func glow(house: Int, at t: Double) -> Double {
        let lead = t.truncatingRemainder(dividingBy: 12)
        let behind = (lead - Double(house - 1) + 12).truncatingRemainder(dividingBy: 12)
        return max(0, 1 - behind / 3)
    }

    /// The square, its diagonals, and the inner diamond.
    private static func outline(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLines([
            CGPoint(x: rect.maxX, y: rect.midY),
            CGPoint(x: rect.midX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.midY),
            CGPoint(x: rect.midX, y: rect.minY),
        ])
        return path
    }
}

/// The blinking block shown while text is still arriving. Time-driven for
/// the same reason as `ShimmerText`.
struct StreamingCaret: View {
    var active: Bool

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 0.6)) { context in
            let phase = Int(context.date.timeIntervalSinceReferenceDate / 0.6)
            let visible = !active || phase.isMultiple(of: 2)
            Capsule()
                .fill(Theme.accent)
                .frame(width: 3, height: 17)
                .opacity(visible ? 1 : 0)
                .accessibilityHidden(true)
        }
    }
}

/// Past readings and a new reading in one outlined capsule, split by a
/// hairline: the two things you do with conversations, kept together.
private struct HeaderActions: View {
    let onHistory: () -> Void
    /// Nil when there is nothing to start over from; the button then shows
    /// as unavailable rather than disappearing, so the capsule keeps its size.
    let onNew: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            button("clock.arrow.circlepath", label: L10n.string("Past readings"), action: onHistory)
            Rectangle().fill(Theme.line).frame(width: Theme.lineWidth, height: 20)
            button("square.and.pencil", label: L10n.string("New reading"), action: onNew ?? {})
                .disabled(onNew == nil)
                .opacity(onNew == nil ? 0.35 : 1)
        }
        .background {
            Capsule().fill(Theme.fg.opacity(0.04))
            Capsule().strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
        }
    }

    private func button(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.scaled(size: 15, weight: .semibold))
                .foregroundStyle(Theme.fg)
                .frame(width: 48, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle())
        .accessibilityLabel(label)
    }
}
