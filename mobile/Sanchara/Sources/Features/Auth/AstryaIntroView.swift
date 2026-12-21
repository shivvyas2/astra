import AVFoundation
import SwiftUI

/// The film contains only the illustrations. Captions and navigation stay
/// native so the same movie works in all three languages and in split view.
struct AstryaIntroView: View {
    let identity: Namespace.ID
    var autoContinue = false
    let onFinish: () -> Void
    @State private var film = IntroPlayback()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var textSize

    private var manual: Bool { reduceMotion || voiceOver || textSize.isAccessibilitySize || film.failed }
    private var last: Bool { film.chapter == 3 }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height && geo.size.width > 700
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Spacer()
                    if !manual {
                        CircleButton(systemImage: film.muted ? "speaker.slash" : "speaker.wave.2",
                                     label: film.muted ? L10n.string("Turn sound on") : L10n.string("Turn sound off")) {
                            film.muted.toggle()
                        }
                    }
                    Button("Skip", action: finish)
                        .font(.brutBody(15)).frame(minWidth: 54, minHeight: 44)
                }
                .padding(.horizontal, 24).padding(.top, 8)
                GeometryReader { space in
                    let side = min(space.size.width * (wide ? 0.51 : 1),
                                   space.size.height * (wide ? 1 : 0.63), 640)
                    ScrollView {
                        let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                        layout {
                            ZStack {
                                if film.failed {
                                    Image("Logo").resizable().scaledToFit().frame(width: side * 0.4)
                                        .foregroundStyle(Theme.accent)
                                } else {
                                    IntroScreen(player: film.player)
                                        .mask(RadialGradient(colors: [.white, .clear], center: .center,
                                                             startRadius: side * 0.445, endRadius: side * 0.505))
                                }
                            }
                            .frame(width: side, height: side).accessibilityHidden(true)
                            caption
                                .frame(maxWidth: wide ? .infinity : 560)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 14)
                        }
                        .frame(maxWidth: .infinity, minHeight: space.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .opacity(manual ? 1 : 1 - film.fade(from: 23.7, to: 24.65))
                    .overlay {
                        if !manual && last && film.fade(from: 24.25, to: 25.55) > 0 {
                            wordmark
                                .frame(width: min(space.size.width * 0.37, space.size.height * 0.6, 225))
                                .opacity(film.fade(from: 24.25, to: 25.55))
                                .allowsHitTesting(false)
                        }
                    }
                }
                controls
                    .frame(maxWidth: 560).padding(.horizontal, 24).padding(.bottom, 16)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.fg)
        .onAppear { film.start(manual: manual, active: phase == .active) }
        .onChange(of: manual) { _, value in film.setManual(value) }
        .onChange(of: phase) { _, value in film.setActive(value == .active) }
        .task(id: film.ended && phase == .active && !manual && autoContinue) {
            guard film.ended, phase == .active, !manual, autoContinue else { return }
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            finish()
        }
        .onDisappear { film.stop() }
        .accessibilityAction(.escape, finish)
    }

    private var wordmark: some View {
        Image("Logo").resizable().scaledToFit()
            .matchedGeometryEffect(id: "astrya", in: identity)
            .foregroundStyle(Theme.accent).accessibilityLabel("Astrya")
    }

    private var caption: some View {
        let scene = film.chapter
        let words: (String, String, String) = switch scene {
        case 0: (L10n.string("Birth chart"), film.opening,
                 L10n.string("Astrya uses your birth date, time and place to calculate where the Sun, Moon and planets were."))
        case 1: (L10n.string("Vedic and Western"), L10n.string("One sky, two charts"),
                 L10n.string("Vedic astrology measures from the stars. Western astrology measures from the seasons."))
        case 2: (L10n.string("Numerology"), L10n.string("Your birth number"),
                 L10n.string("Born on the 24th? In numerology, your birth number is 6. Astrya adds the digits of your day of birth."))
        default: (L10n.string("Your reading"), L10n.string("Ask about your future"),
                  L10n.string("AI interprets your chart. Check the placements behind a reading and track which predictions come true."))
        }
        return VStack(spacing: 12) {
            Text(words.0.uppercased()).font(.brutMono(12, weight: .semibold))
                .tracking(AppLanguage.shared.code == "en" ? 2.5 : 0).foregroundStyle(Theme.accent)
            // Reserve the whole line so centered text stays put as letters appear.
            let count = scene == 0 && !manual ? film.typedCount : words.1.count
            (Text(verbatim: String(words.1.prefix(count))).foregroundStyle(Theme.fg)
             + Text(verbatim: String(words.1.dropFirst(count))).foregroundStyle(.clear))
                .font(.system(.largeTitle, design: .serif))
                .accessibilityLabel(words.1)
            Text(words.2).font(.brutBody(17)).lineSpacing(3).foregroundStyle(Theme.fg.opacity(0.85))
            if manual && last { wordmark.frame(width: 88).padding(.top, 8) }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .id(scene).transition(.opacity).animation(manual ? nil : .easeOut(duration: 0.35), value: scene)
    }

    private var controls: some View {
        VStack(spacing: 18) {
            HStack(spacing: 6) {
                ForEach(0..<4) { i in
                    Capsule().fill(Theme.line).frame(height: 3)
                        .overlay(alignment: .leading) {
                            GeometryReader { bar in
                                Capsule().fill(Theme.accent).frame(width: bar.size.width * film.progress(i))
                            }
                        }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Page \(film.chapter + 1) of \(4)")
            HStack(spacing: 12) {
                if film.chapter > 0 {
                    CircleButton(systemImage: "arrow.left", label: L10n.string("Previous chapter"), size: 52) {
                        film.jump(film.chapter - 1)
                    }
                }
                if !manual {
                    CircleButton(systemImage: film.ended ? "arrow.counterclockwise" : film.playing ? "pause.fill" : "play.fill",
                                 label: film.ended ? L10n.string("Replay introduction") : film.playing ? L10n.string("Pause introduction") : L10n.string("Play introduction"),
                                 size: 52) { film.toggle() }
                }
                SancharaPrimaryButton(title: last ? L10n.string("Continue") : L10n.string("Next"), kind: .accent) {
                    if last { finish() } else { film.jump(film.chapter + 1) }
                }
            }
        }
    }

    private func finish() { film.stop(); onFinish() }
}

private struct IntroScreen: UIViewRepresentable {
    let player: AVPlayer
    class Screen: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }
    func makeUIView(context: Context) -> Screen {
        let view = Screen()
        (view.layer as? AVPlayerLayer)?.player = player
        return view
    }
    func updateUIView(_ uiView: Screen, context: Context) {}
}

@MainActor @Observable
private final class IntroPlayback {
    // Made when the film starts, not when SwiftUI builds the view's state.
    @ObservationIgnored lazy var player = AVPlayer()
    private let cuts = [0.0, 6, 13, 19, 26]
    private let stills = [3.0, 11, 17.2, 22]
    private let cues = [7.5, 10.5, 14.6, 16.8, 21.4]
    @ObservationIgnored private lazy var keyTap = UIImpactFeedbackGenerator(style: .soft)
    private var endObserver: Any?
    let opening = L10n.string("The sky at your birth")
    var typedCount: Int { letters(at: time) }

    private func letters(at seconds: Double) -> Int {
        min(opening.count, max(0, Int((seconds - 0.22) / 0.085)))
    }

    func fade(from start: Double, to end: Double) -> Double {
        let x = min(1, max(0, (time - start) / (end - start)))
        return x * x * (3 - 2 * x)
    }
    private var observer: Any?
    private var active = false
    private var manual = false
    private var time = 0.0
    private var seekID = 0
    private var seeking = false
    var chapter = 0
    var failed = false
    var playing = true
    var ended = false
    var muted = true {
        didSet {
            player.isMuted = muted
            IntroAudio.apply(muted: muted)
        }
    }

    func progress(_ i: Int) -> CGFloat {
        if i != chapter { return i < chapter ? 1 : 0 }
        if manual || ended { return 1 }
        return min(1, max(0, (time - cuts[i]) / (cuts[i+1] - cuts[i])))
    }

    func start(manual: Bool, active: Bool) {
        guard observer == nil else { return }
        guard let url = Bundle.main.url(forResource: "AstryaIntro", withExtension: "mp4") else {
            failed = true
            setManual(true)
            return
        }
        self.active = active
        IntroAudio.apply(muted: true)
        player.isMuted = muted
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] moment in
            MainActor.assumeIsolated { self?.tick(moment.seconds) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishFilm() }
        }
        setManual(manual)
    }

    /// The film is over: by the last tick, or by the player's own end signal
    /// when the final tick lands before the last frame.
    private func finishFilm() {
        guard !ended, !manual else { return }
        ended = true
        playing = false
        chapter = 3
        player.pause()
    }

    private func tick(_ now: Double) {
        if player.currentItem?.status == .failed { failed = true; return }
        guard active, playing, !manual, !seeking, now.isFinite, now >= time else { return }
        // Use the movie clock so pauses, backgrounding and seeks never queue taps.
        if typedCount < opening.count {
            let next = letters(at: now)
            if next > typedCount, now - time < 0.15, opening.prefix(next).last?.isWhitespace == false {
                keyTap.impactOccurred(intensity: 0.36)
                keyTap.prepare()
            }
        }
        if let cue = cues.first(where: { time < $0 && $0 <= now }), now - cue < 0.15 {
            UIImpactFeedbackGenerator(style: cue == 21.4 ? .medium : .light).impactOccurred(intensity: 0.65)
        }
        time = now
        chapter = min(3, cuts.lastIndex(where: { $0 <= now }) ?? 0)
        if now >= 25.96 { finishFilm() }
    }

    func setActive(_ value: Bool) {
        active = value
        if active && playing && !manual && !seeking { player.play() } else { player.pause() }
    }

    func setManual(_ value: Bool) {
        manual = value
        playing = !value
        jump(chapter)
    }

    func jump(_ index: Int) {
        if ended { playing = !manual }
        ended = false
        chapter = index
        player.pause()
        time = manual || !playing ? stills[index] : cuts[index]
        guard !failed else { return }
        seeking = true
        seekID += 1
        let request = seekID
        player.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] done in
            Task { @MainActor in
                guard let self, self.seekID == request else { return }
                self.seeking = false
                if done { self.setActive(self.active) } else { self.failed = true }
            }
        }
    }

    func toggle() {
        if ended { jump(0); return }
        playing.toggle()
        setActive(active)
    }

    func stop() {
        active = false
        seekID += 1
        player.pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player.replaceCurrentItem(with: nil)
        IntroAudio.release()
    }
}

/// The introduction's sound. The film is muted by default and must not
/// interrupt the person's music; turning sound on is a request to be heard,
/// so it plays even with the ringer switch off. Errors are ignored: audio
/// must never block the film. The session calls need a device to observe.
enum IntroAudio {
    static func category(muted: Bool) -> AVAudioSession.Category { muted ? .ambient : .playback }

    static func apply(muted: Bool) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(category(muted: muted))
        try? session.setActive(true)
    }

    /// Back to mixing, and tell other apps they may resume.
    static func release() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(category(muted: true))
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}
