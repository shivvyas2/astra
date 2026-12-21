import AVFoundation
import CoreHaptics
import CoreMotion
import SwiftUI

/// The introduction's timings, captions and haptic cues, as data. The movie
/// holds only the pictures; everything here is drawn or played by the app
/// from the player's clock, so it works in every language and pauses with
/// the film.
enum IntroFilm {
    static let length = 26.0
    /// The scene fades to black, and the logo comes up in its place.
    static let sceneFade = 23.7...24.65
    static let logoIn = 24.25...25.55
    /// The movie's size in pixels, and the centre of its action: sized to the
    /// width, at 41% of the height, with the lower third left for captions.
    static let size = CGSize(width: 1080, height: 1920)
    static let centre = CGPoint(x: 540, y: 787)
    /// The square around the centre that holds the rings, Earth and Moon.
    static let action: CGFloat = 1080

    struct Caption {
        let start: Double
        let end: Double
        let label: String
        let headline: String
        let body: String
    }

    /// One caption per chapter, from the start to the scene's fade.
    static var captions: [Caption] {
        [
            Caption(start: 0, end: 6, label: L10n.string("Birth chart"), headline: L10n.string("The sky at your birth"),
                    body: L10n.string("Astrya uses your birth date, time and place to calculate where the Sun, Moon and planets were.")),
            Caption(start: 6, end: 13, label: L10n.string("Vedic and Western"), headline: L10n.string("One sky, two charts"),
                    body: L10n.string("Vedic astrology measures from the stars. Western astrology measures from the seasons.")),
            Caption(start: 13, end: 19, label: L10n.string("Numerology"), headline: L10n.string("Your birth number"),
                    body: L10n.string("Born on the 24th? In numerology, your birth number is 6. Astrya adds the digits of your day of birth.")),
            Caption(start: 19, end: sceneFade.lowerBound, label: L10n.string("Your reading"), headline: L10n.string("Ask about your future"),
                    body: L10n.string("AI interprets your chart. Check the placements behind a reading and track which predictions come true.")),
        ]
    }

    static func caption(at time: Double) -> Caption? {
        captions.first { $0.start <= time && time < $0.end }
    }

    /// The first headline types itself: one character every 85 ms after a
    /// short lead-in.
    static func letters(at time: Double, of count: Int) -> Int {
        min(count, max(0, Int((time - 0.22) / 0.085)))
    }

    struct Cue: Equatable {
        enum Kind: Equatable {
            /// A firm tap on a beat of the score.
            case firm
            /// A slow rise under the eclipse, until the given second.
            case swell(until: Double)
            /// The one strong tap as the eclipse lands.
            case strong
        }
        let time: Double
        let kind: Kind
        let intensity: Float
    }

    static let cues: [Cue] = [
        Cue(time: 7.5, kind: .firm, intensity: 0.7),
        Cue(time: 10.5, kind: .firm, intensity: 0.7),
        Cue(time: 14.6, kind: .firm, intensity: 0.7),
        Cue(time: 16.8, kind: .firm, intensity: 0.7),
        Cue(time: 19.0, kind: .swell(until: 21.4), intensity: 0.55),
        Cue(time: 21.4, kind: .strong, intensity: 1),
    ]

    /// How late a cue may still be felt. Later than this it is dropped, so a
    /// seek or a stalled clock never plays a beat out of time.
    static let lateness = 0.15

    /// The cues the clock passed between two ticks.
    static func due(after previous: Double, upTo now: Double) -> [Cue] {
        cues.filter { previous < $0.time && $0.time <= now && now - $0.time < lateness }
    }

    /// Once the scene has begun to fade, the introduction ends at most this
    /// long after, whatever the player does.
    static let fallback = 2.5

    /// Whether to hand over to the sign-in screen now. `sinceFade` is wall
    /// time since the scene began to fade (nil before), so a player that
    /// stalls or is interrupted near the end can never leave the logo on
    /// black for ever.
    static func shouldFinish(time: Double, sinceFade: Double?, playing: Bool) -> Bool {
        if time >= length - 0.04 { return true }
        guard let sinceFade else { return false }
        if sinceFade >= fallback { return true }
        // Stopped with the logo fully up: there is nothing left to see.
        return !playing && time >= logoIn.upperBound
    }

    /// Skip is there until the scene has faded out.
    /// How long the logo holds still, fully up, before it travels.
    static let beat = 0.3

    /// How long it takes to bring the logo fully up when the film is left
    /// at `time`: nothing once the film has brought it up, a quick fade
    /// when a tap catches it still coming up, the scene's own fade on Skip.
    static func reveal(at time: Double) -> Double {
        if time >= logoIn.upperBound { return 0 }
        return time < sceneFade.upperBound ? 0.45 : 0.3
    }

    static func skipShown(at time: Double) -> Bool { time < sceneFade.upperBound }

    /// After that, a tap anywhere moves on.
    static func tapFinishes(at time: Double) -> Bool { !skipShown(at: time) }

    /// Fill the screen on an upright phone; anywhere else show the whole
    /// centre of the picture and let the edges melt into the background.
    enum Fit: Equatable { case fill, whole }

    static func fit(_ container: CGSize) -> Fit {
        guard container.width > 0, container.height > 0 else { return .fill }
        return (1.6...2.4).contains(container.height / container.width) ? .fill : .whole
    }

    /// Where the movie is drawn, in the container's points.
    static func filmFrame(in container: CGSize) -> CGRect {
        switch fit(container) {
        case .fill:
            let scale = max(container.width / size.width, container.height / size.height)
            let film = CGSize(width: size.width * scale, height: size.height * scale)
            return CGRect(x: (container.width - film.width) / 2, y: (container.height - film.height) / 2,
                          width: film.width, height: film.height)
        case .whole:
            // The centre square fits the width, and 80% of the height so
            // the captions keep some room under it.
            let scale = min(container.width / action, container.height * 0.8 / action)
            let film = CGSize(width: size.width * scale, height: size.height * scale)
            return CGRect(x: (container.width - film.width) / 2, y: container.height * 0.41 - centre.y * scale,
                          width: film.width, height: film.height)
        }
    }

    /// The centre square, in the container's points.
    static func actionFrame(in container: CGSize) -> CGRect {
        let film = filmFrame(in: container)
        let scale = film.width / size.width
        let side = action * scale
        return CGRect(x: film.minX + centre.x * scale - side / 2, y: film.minY + centre.y * scale - side / 2,
                      width: side, height: side)
    }
}

/// Turns the player's clock into haptic cues: each cue once, as the clock
/// passes it, and none after the film is stopped (Skip).
struct IntroCueClock {
    private(set) var time = 0.0
    private(set) var stopped = false

    mutating func advance(to now: Double) -> [IntroFilm.Cue] {
        guard !stopped, now.isFinite, now >= time else { return [] }
        defer { time = now }
        return IntroFilm.due(after: time, upTo: now)
    }

    mutating func stop() { stopped = true }
}

/// The first run's hand-over to the sign-in screen. While the logo holds
/// alone on black, the form is built under the film, so that nothing is
/// built or laid out while the logo travels; then the film goes.
struct IntroHandOver {
    private(set) var formReady = false
    mutating func prepare() { formReady = true }
    /// Whether the form is there: always without the introduction, and
    /// under it once prepared.
    func showsForm(introShowing: Bool) -> Bool { !introShowing || formReady }
}

/// The first-run introduction: one film, full screen, with Skip as its only
/// control. When it ends, or on Skip, the logo is left on black and
/// `onFinish` hands over to the sign-in screen, which the logo travels to.
struct AstryaIntroView: View {
    let identity: Namespace.ID
    /// For pictures of the screen: a frame of the film and the second it was
    /// taken at, in place of the player (which draws blank in a snapshot).
    var still: (frame: UIImage, time: Double)?
    /// The logo is up and holding: the status bar is back and the screen
    /// underneath can be built, before anything moves.
    var onPrepare: () -> Void = {}
    let onFinish: () -> Void

    @State private var film = IntroPlayback()
    @State private var tilt = IntroTilt()
    @State private var leaving = false
    @State private var finished = false
    /// Handing over: the logo is up, or coming up, and the travel is next.
    @State private var handingOver = false
    /// The status bar is back, during the logo's beat alone, so its
    /// return never moves the screen underneath while the logo travels.
    @State private var prepared = false
    /// The film layer stays clear until its first frame is ready, then fades in.
    @State private var showing = false
    /// When the scene began to fade, for the fallback end.
    @State private var fadeBegan: Date?
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var time: Double { still?.time ?? film.time }

    private func fade(_ range: ClosedRange<Double>) -> Double {
        let x = min(1, max(0, (time - range.lowerBound) / (range.upperBound - range.lowerBound)))
        return x * x * (3 - 2 * x)
    }

    private var sceneOpacity: Double { leaving ? 0 : 1 - fade(IntroFilm.sceneFade) }
    private var logoOpacity: Double { leaving ? 1 : fade(IntroFilm.logoIn) }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                let size = geo.size
                let frame = IntroFilm.filmFrame(in: size)
                let whole = IntroFilm.fit(size) == .whole
                ZStack {
                    Theme.bg
                    if whole { IntroStars(tilt: .zero, size: size) }
                    filmLayer(whole: whole, feather: min(frame.width, frame.height) * 0.12)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                        .opacity(still != nil || showing ? sceneOpacity : 0)
                        .animation(.easeOut(duration: 0.4), value: showing)
                    if !reduceMotion {
                        IntroStars(tilt: tilt.offset, size: size)
                            .opacity(sceneOpacity)
                        IntroTouchGlow()
                    }
                    // Keeps the captions readable over the dust and stars.
                    LinearGradient(stops: [.init(color: Theme.bg.opacity(0), location: 0),
                                           .init(color: Theme.bg.opacity(0.72), location: 0.55),
                                           .init(color: Theme.bg.opacity(0.9), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: size.height * 0.4)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .opacity(sceneOpacity)
                        .allowsHitTesting(false)
                    logo
                        .frame(width: min(size.width * 0.37, 225))
                        .position(x: size.width / 2, y: frame.minY + IntroFilm.centre.y * frame.width / IntroFilm.size.width)
                        .opacity(logoOpacity)
                        .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Skip", action: skip)
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.fg)
                        .padding(.horizontal, 18)
                        .frame(minWidth: 64, minHeight: 44)
                        .background(Capsule().fill(Theme.bg.opacity(0.42)))
                        .overlay(Capsule().strokeBorder(Theme.fg.opacity(0.16), lineWidth: Theme.lineWidth))
                        .contentShape(Capsule())
                        .accessibilitySortPriority(1)
                        // Gone once the logo has the screen to itself.
                        .opacity(sceneOpacity)
                        .allowsHitTesting(!leaving && IntroFilm.skipShown(at: time))
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                Spacer(minLength: 0)
                captions
                    .opacity(sceneOpacity)
                    .padding(.horizontal, 26)
                    .padding(.bottom, 20)
                    .frame(maxWidth: 560)
            }
            .frame(maxWidth: .infinity)
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.fg)
        // Nothing on the film but Skip. The status bar comes back while the
        // logo holds alone, before the hand-over.
        .statusBarHidden(!prepared)
        // Once Skip has gone with the scene, a tap anywhere moves on.
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded {
            if IntroFilm.tapFinishes(at: time) { handOver() }
        })
        .onAppear(perform: start)
        .onChange(of: phase) { _, value in
            let active = value == .active
            film.setActive(active)
            // Motion only while the app is in front.
            if active, !reduceMotion, !leaving, !finished { tilt.start() } else { tilt.stop() }
        }
        .onChange(of: film.ended) { _, ended in if ended { end() } }
        .onChange(of: film.failed) { _, failed in if failed { finish() } }
        .onChange(of: time >= IntroFilm.sceneFade.lowerBound) { _, faded in
            if faded, fadeBegan == nil, still == nil { fadeBegan = .now }
        }
        .task(id: fadeBegan) {
            // Does not wait on the player: an interruption near the end that
            // stops it still ends the introduction.
            guard let began = fadeBegan else { return }
            while !Task.isCancelled, !finished, !handingOver {
                try? await Task.sleep(for: .milliseconds(200))
                if IntroFilm.shouldFinish(time: time, sinceFade: Date().timeIntervalSince(began), playing: film.isPlaying) {
                    handOver()
                    return
                }
            }
        }
        .onDisappear {
            film.stop()
            tilt.stop()
        }
        .accessibilityAction(.escape, skip)
    }

    @ViewBuilder
    private func filmLayer(whole: Bool, feather: CGFloat) -> some View {
        let picture = Group {
            if let still {
                Image(uiImage: still.frame).resizable()
            } else {
                IntroScreen(player: film.player) { showing = true }
            }
        }
        if whole {
            // No rectangle of film: its edges melt into the stars around it.
            picture.mask(Rectangle().padding(feather).blur(radius: feather * 0.8))
        } else {
            picture
        }
    }

    private var logo: some View {
        Image("Logo").resizable().scaledToFit()
            // Under Reduce Motion the logo does not travel: the two screens
            // simply cross-fade.
            .matchedGeometryEffect(id: reduceMotion ? "astrya.still" : "astrya", in: identity)
            .foregroundStyle(Theme.accent)
    }

    @ViewBuilder
    private var captions: some View {
        let caption = IntroFilm.caption(at: time)
        ZStack {
            if let caption {
                IntroCaptionView(caption: caption,
                                 typed: caption.start == 0 ? IntroFilm.letters(at: time, of: caption.headline.count) : nil,
                                 animated: !reduceMotion)
                    .id(caption.start)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.35), value: caption?.start)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onChange(of: caption?.start) { _, start in
            guard voiceOver, start != nil, let caption = IntroFilm.caption(at: time) else { return }
            AccessibilityNotification.Announcement("\(caption.label). \(caption.headline). \(caption.body)").post()
        }
    }

    private func start() {
        guard still == nil else { return }
        guard film.start(active: phase == .active) else {
            // No film to show: straight to the sign-in screen.
            finished = true
            onFinish()
            return
        }
        if !reduceMotion { tilt.start() }
        if voiceOver, let caption = IntroFilm.caption(at: 0) {
            AccessibilityNotification.Announcement("\(caption.label). \(caption.headline). \(caption.body)").post()
        }
    }

    /// The film's own end: the logo is already up on black.
    private func end() { handOver() }

    /// Skip: the film fades from wherever it is and the logo comes up, then
    /// the same hand-over as the film's own end.
    private func skip() { handOver() }

    /// Every way out of the film ends the same way: the logo fully up, then
    /// the status bar back and the screen underneath built while the logo
    /// holds still for a beat, then the travel. Nothing appears or is laid
    /// out while the logo moves.
    private func handOver() {
        guard !handingOver, !finished else { return }
        handingOver = true
        let reveal = reduceMotion ? min(IntroFilm.reveal(at: time), 0.25) : IntroFilm.reveal(at: time)
        film.stop()
        tilt.stop()
        if reveal > 0 {
            withAnimation(.easeInOut(duration: reveal)) { leaving = true }
        } else {
            // Already up; this only keeps it up once the player lets go.
            leaving = true
        }
        Task {
            try? await Task.sleep(for: .seconds(reveal))
            prepared = true
            onPrepare()
            try? await Task.sleep(for: .seconds(IntroFilm.beat))
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        film.stop()
        tilt.stop()
        onFinish()
    }
}

/// One chapter's words: a small accent label, the serif headline and one
/// sentence. Each word rises and clears from a blur, staggered, about half a
/// second in all; the first headline types itself instead.
private struct IntroCaptionView: View {
    let caption: IntroFilm.Caption
    /// Characters of the headline shown, while it types.
    let typed: Int?
    let animated: Bool

    private var labelWords: [String] { words(caption.label.uppercased()) }
    private var headlineWords: [String] { words(caption.headline) }
    private var bodyWords: [String] { words(caption.body) }

    var body: some View {
        let total = labelWords.count + (typed == nil ? headlineWords.count : 0) + bodyWords.count
        let step = min(0.035, 0.2 / Double(max(total, 1)))
        VStack(spacing: 10) {
            line(labelWords, from: 0, step: step, spacing: 6) {
                Text(verbatim: $0).font(.brutMono(12, weight: .semibold))
                    .tracking(AppLanguage.shared.code == "en" ? 2.5 : 0).foregroundStyle(Theme.accent)
            }
            if let typed {
                // Reserve the whole line so centred text stays put as letters appear.
                (Text(verbatim: String(caption.headline.prefix(typed))).foregroundStyle(Theme.fg)
                 + Text(verbatim: String(caption.headline.dropFirst(typed))).foregroundStyle(.clear))
                    .font(.system(.title, design: .serif))
                    .multilineTextAlignment(.center)
            } else {
                line(headlineWords, from: labelWords.count, step: step, spacing: 8) {
                    Text(verbatim: $0).font(.system(.title, design: .serif)).foregroundStyle(Theme.fg)
                }
            }
            line(bodyWords, from: labelWords.count + (typed == nil ? headlineWords.count : 0), step: step, spacing: 5) {
                Text(verbatim: $0).font(.brutBody(16)).foregroundStyle(Theme.fg.opacity(0.88))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption.label). \(caption.headline). \(caption.body)")
    }

    private func words(_ text: String) -> [String] {
        text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    }

    private func line<Word: View>(_ words: [String], from first: Int, step: Double, spacing: CGFloat,
                                  word: @escaping (String) -> Word) -> some View {
        WordFlow(spacing: spacing, lineSpacing: 3) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, text in
                RisingWord(delay: animated ? Double(first + index) * step : nil) { word(text) }
            }
        }
    }
}

/// A word that rises a few points and clears from a blur as it appears.
/// Without a delay it is simply there.
private struct RisingWord<Content: View>: View {
    let delay: Double?
    @ViewBuilder let content: Content
    @State private var shown = false

    var body: some View {
        content
            .opacity(shown || delay == nil ? 1 : 0)
            .blur(radius: shown || delay == nil ? 0 : 6)
            .offset(y: shown || delay == nil ? 0 : 10)
            .onAppear {
                guard let delay else { return }
                withAnimation(.easeOut(duration: 0.3).delay(delay)) { shown = true }
            }
    }
}

/// Lays words out in centred lines, wrapping where the next will not fit.
struct WordFlow: Layout {
    /// Words filled into lines, each line as full as `width` allows.
    private static func greedyRows(_ widths: [CGFloat], _ spacing: CGFloat, _ width: CGFloat) -> [[Int]] {
        var rows: [[Int]] = []
        var used: CGFloat = 0
        for (index, word) in widths.enumerated() {
            if let last = rows.last, !last.isEmpty, used + spacing + word <= width {
                rows[rows.count - 1].append(index)
                used += spacing + word
            } else {
                rows.append([index])
                used = word
            }
        }
        return rows
    }

    /// As few lines as fit in `width`, made as even as they can be: the
    /// narrowest width that still needs no more lines, so the last line is
    /// never left with one word when the words could be shared out.
    static func balancedRows(widths: [CGFloat], spacing: CGFloat, width: CGFloat) -> [[Int]] {
        let greedy = greedyRows(widths, spacing, width)
        guard greedy.count > 1 else { return greedy }
        var low = widths.max() ?? 0, high = width
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if greedyRows(widths, spacing, middle).count <= greedy.count { high = middle } else { low = middle }
        }
        return greedyRows(widths, spacing, high)
    }

    var spacing: CGFloat
    var lineSpacing: CGFloat

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let rows = Self.balancedRows(widths: sizes.map(\.width), spacing: spacing, width: width)
        return rows.isEmpty ? [[]] : rows.map { $0.map { ($0, sizes[$0]) } }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = rows(width, subviews)
        let height = rows.reduce(0) { $0 + ($1.map(\.size.height).max() ?? 0) } + lineSpacing * CGFloat(max(rows.count - 1, 0))
        let widest = rows.map { row in row.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(row.count - 1, 0)) }.max() ?? 0
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            let rowWidth = row.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(row.count - 1, 0))
            let rowHeight = row.map(\.size.height).max() ?? 0
            var x = bounds.midX - rowWidth / 2
            for item in row {
                subviews[item.index].place(at: CGPoint(x: x, y: y + rowHeight - item.size.height),
                                           proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += rowHeight + lineSpacing
        }
    }
}

/// A sparse layer of small stars over the film that shifts a few points
/// with the tilt of the phone; nearer stars shift more.
private struct IntroStars: View {
    let tilt: CGSize
    let size: CGSize

    /// Fixed positions, so the layer looks the same on every run.
    private static let stars: [(x: Double, y: Double, r: Double, a: Double, depth: Double)] = {
        var seed: UInt64 = 2_718_281
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 33) / Double(1 << 31)
        }
        return (0..<70).map { _ in (next(), next(), 0.6 + next() * 1.1, 0.25 + next() * 0.5, 0.4 + next() * 0.6) }
    }()

    var body: some View {
        Canvas { context, canvas in
            for star in Self.stars {
                let x = star.x * canvas.width + tilt.width * star.depth
                let y = star.y * canvas.height + tilt.height * star.depth
                context.fill(Path(ellipseIn: CGRect(x: x - star.r, y: y - star.r, width: star.r * 2, height: star.r * 2)),
                             with: .color(Theme.fg.opacity(star.a)))
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}

/// Touching the screen leaves a soft lime glow under the finger with a short
/// trail. It never pauses, seeks or skips the film.
private struct IntroTouchGlow: View {
    private struct Mark { let point: CGPoint; let at: Date }
    @State private var marks: [Mark] = []
    @State private var touching = false
    private let life = 0.6

    var body: some View {
        SwiftUI.TimelineView(.animation(paused: marks.isEmpty)) { timeline in
            Canvas { context, _ in
                let now = timeline.date
                for (index, mark) in marks.enumerated() {
                    let left = 1 - now.timeIntervalSince(mark.at) / life
                    guard left > 0 else { continue }
                    let radius = 10 + 26 * left
                    let glow = Gradient(colors: [Theme.accent.opacity(0.32 * left), Theme.accent.opacity(0)])
                    context.fill(Path(ellipseIn: CGRect(x: mark.point.x - radius, y: mark.point.y - radius,
                                                        width: radius * 2, height: radius * 2)),
                                 with: .radialGradient(glow, center: mark.point, startRadius: 0, endRadius: radius))
                    if index > 0 {
                        var trail = Path()
                        trail.move(to: marks[index - 1].point)
                        trail.addLine(to: mark.point)
                        context.stroke(trail, with: .color(Theme.accent.opacity(0.35 * left)),
                                       style: StrokeStyle(lineWidth: 3 * left, lineCap: .round))
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !touching {
                        touching = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.5)
                    }
                    let now = Date()
                    marks.removeAll { now.timeIntervalSince($0.at) > life }
                    marks.append(Mark(point: value.location, at: now))
                }
                .onEnded { _ in
                    touching = false
                    Task {
                        try? await Task.sleep(for: .seconds(life + 0.05))
                        let now = Date()
                        marks.removeAll { now.timeIntervalSince($0.at) > life }
                    }
                }
        )
    }
}

private struct IntroScreen: UIViewRepresentable {
    let player: AVPlayer
    /// Called once the first frame can be shown.
    let onReady: () -> Void

    class Screen: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var ready: NSKeyValueObservation?
    }

    func makeUIView(context: Context) -> Screen {
        let view = Screen()
        let layer = view.layer as? AVPlayerLayer
        layer?.player = player
        layer?.videoGravity = .resize
        view.backgroundColor = .clear
        let onReady = onReady
        view.ready = layer?.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { onReady() }
        }
        return view
    }

    func updateUIView(_ uiView: Screen, context: Context) {}

    static func dismantleUIView(_ uiView: Screen, coordinator: ()) {
        uiView.ready = nil
    }
}

/// The tilt of the phone, as a small offset for the star layer. Device
/// motion needs no permission; without it the stars simply stay put.
@MainActor @Observable
private final class IntroTilt {
    var offset = CGSize.zero
    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var reference: CMAttitude?

    /// On a phone only: the iPhone app is upright-only, so roll and pitch
    /// always map to the screen's x and y. An iPad turns, and its stars stay
    /// still rather than drift the wrong way.
    static var isAvailable: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    func start() {
        guard Self.isAvailable, manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        // A fresh reference each time: the phone may be held differently.
        reference = nil
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let attitude = motion?.attitude else { return }
            MainActor.assumeIsolated { self?.update(attitude) }
        }
    }

    private func update(_ attitude: CMAttitude) {
        guard let reference else { reference = attitude.copy() as? CMAttitude; return }
        attitude.multiply(byInverseOf: reference)
        let reach = 9.0
        offset = CGSize(width: max(-reach, min(reach, attitude.roll * 28)),
                        height: max(-reach, min(reach, attitude.pitch * 28)))
    }

    func stop() {
        guard manager.isDeviceMotionActive else { return }
        manager.stopDeviceMotionUpdates()
    }
}

@MainActor @Observable
private final class IntroPlayback {
    // Made when the film starts, not when SwiftUI builds the view's state.
    @ObservationIgnored lazy var player = AVPlayer()
    @ObservationIgnored private lazy var keyTap = UIImpactFeedbackGenerator(style: .soft)
    @ObservationIgnored private let haptics = IntroHaptics()
    @ObservationIgnored private var observer: Any?
    @ObservationIgnored private var endObserver: Any?
    @ObservationIgnored private var status: NSKeyValueObservation?
    @ObservationIgnored private var cues = IntroCueClock()
    private var active = false
    private let opening = L10n.string("The sky at your birth")
    var time = 0.0
    var ended = false
    var failed = false

    /// False when there is no film to play.
    func start(active: Bool) -> Bool {
        guard observer == nil else { return true }
        guard let url = Bundle.main.url(forResource: "AstryaIntro", withExtension: "mp4") else { return false }
        self.active = active
        player.isMuted = IntroAudio.begin().muted
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] moment in
            MainActor.assumeIsolated { self?.tick(moment.seconds) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishFilm() }
        }
        status = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.failed = true }
        }
        if active { player.play() }
        return true
    }

    private func finishFilm() {
        guard !ended else { return }
        ended = true
        player.pause()
        haptics.pause()
    }

    private func tick(_ now: Double) {
        guard active, !ended, now.isFinite, now >= time else { return }
        // The movie's clock, so pauses, backgrounding and stalls never queue taps.
        let typed = IntroFilm.letters(at: time, of: opening.count)
        if typed < opening.count {
            let next = IntroFilm.letters(at: now, of: opening.count)
            if next > typed, now - time < IntroFilm.lateness, opening.prefix(next).last?.isWhitespace == false {
                keyTap.impactOccurred(intensity: 0.36)
                keyTap.prepare()
            }
        }
        for cue in cues.advance(to: now) { haptics.play(cue) }
        time = now
        if now >= IntroFilm.length - 0.04 { finishFilm() }
    }

    func setActive(_ value: Bool) {
        guard observer != nil, !ended else { return }
        active = value
        if active {
            player.play()
            haptics.resume(at: time)
        } else {
            player.pause()
            haptics.pause()
        }
    }

    /// Whether the film is actually moving (not paused, stalled or interrupted).
    var isPlaying: Bool { player.timeControlStatus == .playing }

    func stop() {
        active = false
        cues.stop()
        player.pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        status = nil
        player.replaceCurrentItem(with: nil)
        haptics.stop()
        IntroAudio.release()
    }
}

/// The film's haptics: Core Haptics where the phone has it, the ordinary
/// feedback generators where it does not. Failures are ignored; haptics must
/// never hold up the film.
@MainActor
private final class IntroHaptics {
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var swell: CHHapticAdvancedPatternPlayer?
    private lazy var firm = UIImpactFeedbackGenerator(style: .rigid)
    private lazy var strong = UIImpactFeedbackGenerator(style: .heavy)

    /// Started on first use, not when the film appears.
    private func ready() -> CHHapticEngine? {
        guard supported else { return nil }
        if engine == nil {
            engine = try? CHHapticEngine()
            engine?.playsHapticsOnly = true
            engine?.isAutoShutdownEnabled = true
        }
        try? engine?.start()
        return engine
    }

    func play(_ cue: IntroFilm.Cue) {
        switch cue.kind {
        case .firm: tap(cue.intensity, sharpness: 0.7, fallback: firm)
        case .strong: tap(cue.intensity, sharpness: 0.45, fallback: strong)
        case .swell(let until): rise(for: until - cue.time, from: 0.12, intensity: cue.intensity)
        }
    }

    private func tap(_ intensity: Float, sharpness: Float, fallback: UIImpactFeedbackGenerator) {
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: 0)
        if let engine = ready(), let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: CHHapticTimeImmediate)
        } else {
            fallback.impactOccurred(intensity: CGFloat(intensity))
        }
    }

    /// A continuous rumble that grows to full strength over the duration.
    private func rise(for duration: Double, from start: Float, intensity: Float) {
        guard duration > 0.2, let engine = ready() else { return }
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15),
        ], relativeTime: 0, duration: duration)
        let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: start),
            .init(relativeTime: duration, value: 1),
        ], relativeTime: 0)
        guard let pattern = try? CHHapticPattern(events: [event], parameterCurves: [curve]),
              let player = try? engine.makeAdvancedPlayer(with: pattern) else { return }
        try? swell?.stop(atTime: CHHapticTimeImmediate)
        swell = player
        try? player.start(atTime: CHHapticTimeImmediate)
    }

    /// Back from a pause in the middle of the swell: pick it up where the
    /// film is, for what is left of it.
    func resume(at time: Double) {
        for cue in IntroFilm.cues {
            guard case .swell(let until) = cue.kind, cue.time <= time, time < until else { continue }
            let done = Float((time - cue.time) / (until - cue.time))
            rise(for: until - time, from: 0.12 + 0.88 * done, intensity: cue.intensity)
        }
    }

    func pause() {
        try? swell?.stop(atTime: CHHapticTimeImmediate)
        swell = nil
    }

    func stop() {
        pause()
        engine?.stop()
        engine = nil
    }
}

/// The introduction's sound. It plays with the `.ambient` category, so the
/// ringer switch silences it and nothing the person was listening to is
/// interrupted; if something is already playing, the film stays silent.
/// Errors are ignored: audio must never block the film.
enum IntroAudio {
    struct Plan: Equatable {
        let category: AVAudioSession.Category
        let muted: Bool
    }

    static func plan(otherAudioPlaying: Bool) -> Plan {
        Plan(category: .ambient, muted: otherAudioPlaying)
    }

    /// Sets the session up for the film and says whether it should be muted.
    static func begin() -> Plan {
        let session = AVAudioSession.sharedInstance()
        let plan = plan(otherAudioPlaying: session.isOtherAudioPlaying)
        try? session.setCategory(plan.category)
        try? session.setActive(true)
        return plan
    }

    /// Tell other apps they may resume.
    static func release() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
