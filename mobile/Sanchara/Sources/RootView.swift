import StoreKit
import SwiftUI

struct RootView: View {
    @Environment(AuthStore.self) private var auth
    @Namespace private var identity
    @AppStorage("astrya.introSeen") private var introSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Lets the form be built under the film while the logo holds alone.
    @State private var handOver = IntroHandOver()
    /// Read here so a change of language redraws the whole app at once.
    private let language = AppLanguage.shared

    /// The first-run introduction: only on a new install, and never over an
    /// error (a failed sign-in link goes straight to the form). Under Reduce
    /// Motion it is not played unasked; "How Astrya works" still plays it.
    static func showsIntro(seen: Bool, signedInBefore: Bool, hasError: Bool, reduceMotion: Bool) -> Bool {
        !seen && !signedInBefore && !hasError && !reduceMotion
    }

    private var isLoading: Bool {
        if case .loading = auth.state { return true }
        return false
    }

    var body: some View {
        Group {
            switch auth.state {
            case .loading:
                LoadingScreen()
                    .transition(.opacity)
            case .signedOut:
                // Let session restoration and any pending sign-in code take
                // priority. Existing accounts go straight to the form.
                let intro = Self.showsIntro(seen: introSeen, signedInBefore: AuthStore.hasSignedInBefore,
                                            hasError: auth.errorMessage != nil, reduceMotion: reduceMotion)
                ZStack {
                    if handOver.showsForm(introShowing: intro) {
                        // Under the film, the form is built while the logo
                        // holds alone, and rises in once the film has gone.
                        AuthView(identity: identity, holding: intro)
                            .accessibilityHidden(intro)
                            .allowsHitTesting(!intro)
                            // A failed sign-in link also goes straight to the
                            // form. Clearing that error must never reopen the
                            // intro.
                            .onAppear { if !intro { introSeen = true } }
                    }
                    if intro {
                        AstryaIntroView(identity: identity, onPrepare: {
                            #if DEBUG
                            FrameProbe.watchIfAsked(seconds: 0.28, label: "logo beat")
                            #endif
                            handOver.prepare()
                        }) {
                            #if DEBUG
                            FrameProbe.watchIfAsked(seconds: 1.6, label: "hand-over")
                            #endif
                            // The logo travels to its place on the form; under
                            // Reduce Motion the two screens cross-fade.
                            withAnimation(reduceMotion ? .easeInOut(duration: 0.4) : .spring(duration: 0.7, bounce: 0.12)) {
                                introSeen = true
                            }
                        }
                        // Out of the launch screen without a cut.
                        .transition(.opacity)
                        .zIndex(1)
                    }
                }
            case .awaitingCode(let destination):
                VerifyCodeView(destination: destination)
                    // A restored code can predate the intro. Back must return
                    // to the form even if this device has never signed in.
                    .onAppear { introSeen = true }
            case .signedIn:
                Group {
                    if auth.mustChooseNewPassword {
                        NewPasswordView(canSkip: true)
                    } else {
                        SignedInView()
                    }
                }
                .welcomeBackBanner()
            }
        }
        // The launch screen cross-fades into whatever comes first.
        .animation(.easeInOut(duration: 0.4), value: isLoading)
        // Every `Text("…")` below looks its words up in this locale, so the
        // Profile language chip switches the app without a relaunch.
        .environment(\.locale, language.locale)
        // Date pickers read the calendar too: Gregorian, like every date the
        // app writes, even on a phone set to another calendar.
        .modifier(GregorianCalendar())
        .task { await auth.start() }
        .onOpenURL { url in
            // Two kinds of URL arrive here: Supabase's auth callback, and our
            // own scheme from a widget tap. Only the first is for the auth
            // store; handing it a sanchara:// URL would show "link expired".
            if DeepLink.isDeepLink(url) {
                DeepLink.shared.handle(url: url)
            } else {
                Task { await auth.handle(url: url) }
            }
        }
    }
}

/// Puts the Gregorian calendar into the environment, keeping the locale,
/// time zone and week the environment's calendar already had.
private struct GregorianCalendar: ViewModifier {
    @Environment(\.calendar) private var calendar

    func body(content: Content) -> some View {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.locale = calendar.locale
        gregorian.timeZone = calendar.timeZone
        gregorian.firstWeekday = calendar.firstWeekday
        gregorian.minimumDaysInFirstWeek = calendar.minimumDaysInFirstWeek
        return content.environment(\.calendar, gregorian)
    }
}

/// Sends a signed-in user to intake or to their reading, depending on whether
/// a chart has been computed for them yet.
struct SignedInView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.requestReview) private var requestReview
    @State private var profile = ProfileStore()
    /// The step's "finished" is held outside this view, by account, so a
    /// rebuild of this view (an auth state flip) does not bring it back.
    private let pictureStep = PicturePromptLaunch.shared
    /// Accounts the server refused a picture for, on this device. Read once
    /// when this view is made, so a refusal does not pull the step away
    /// while its message is on screen.
    private let refusals: PictureRefusalMemory = UserDefaultsPictureRefusals()
    @State private var refusedAtLaunch = Set(UserDefaults.standard.stringArray(forKey: UserDefaultsPictureRefusals.key) ?? [])

    /// Set when the picture step ends in this launch, so the main screen
    /// that follows can ask for a rating (AppRating.takeTurnAfterPicture).
    @State private var choseAPictureThisLaunch = false

    /// Set 8 seconds after the profile is ready, if the chart has not answered.
    @State private var chartWaitExpired = false

    private var isReady: Bool {
        if case .ready = profile.state { return true }
        return false
    }

    private var account: String { Supa.client.auth.currentUser?.id.uuidString ?? "" }

    var body: some View {
        // Birth details and the chart need no AI. The consent notice stands in
        // front of Ask (MainTabView), and the server checks it on every AI route.
        Group {
            switch PicturePrompt.route(
                state: profile.state, details: profile.details, timeFlag: profile.timeFlag,
                finishedThisLaunch: pictureStep.isSettled(account), waitedTooLong: chartWaitExpired,
                refusedOnDevice: refusedAtLaunch.contains(account)) {
            case .loading:
                LoadingScreen()
            case .intake:
                IntakeView { await profile.load() }
            case .step:
                ChoosePictureView(profile: profile, onRefused: { refusals.insert(account) }) {
                    choseAPictureThisLaunch = true
                    pictureStep.finish(account)
                }
            case .app:
                MainTabView(profile: profile)
                    // From here on the step is never shown to this account
                    // in this launch. Set on appearing, not while drawing.
                    .onAppear { pictureStep.appShown(account) }
                    .task {
                        // A moment after the main screen settles, not over the
                        // launch animation.
                        try? await Task.sleep(for: .seconds(2))
                        guard !Task.isCancelled else { return }
                        let ask = choseAPictureThisLaunch ? AppRating.takeTurnAfterPicture() : AppRating.takeTurnToAsk()
                        if ask { requestReview() }
                    }
            case .failed(let message):
                ZStack {
                    Atmosphere(mood: .dusk)
                    VStack(spacing: 16) {
                        BrutNotice(text: message, tone: .info)
                        SancharaSecondaryButton(title: L10n.string("Try again")) {
                            Task { await profile.load() }
                        }
                        Button("Sign out") { Task { await auth.signOut() } }
                            .buttonStyle(BrutButtonStyle(kind: .quiet))
                    }
                    .frame(maxWidth: 320)
                    .padding(.horizontal, 24)
                }
            }
        }
        .task { await profile.load() }
        // The chart's wait is bounded here, without touching the chart's own
        // request: after the limit the route simply stops waiting for it.
        .task(id: isReady) {
            guard isReady else { return }
            try? await Task.sleep(for: .seconds(PicturePrompt.chartWait))
            chartWaitExpired = true
        }
        .task { await ConsentStore.shared.check() }
        // StoreKit: listen for transactions and sync the entitlement (Features/Billing).
        .task { if PlusStore.isEnabled { PlusStore.shared.start() } }
    }
}

extension View {
    /// The "signed you in" banner, at the top of this screen, inside the
    /// safe area: the screen's own content moves down under it while it
    /// shows, so it never covers a title.
    func welcomeBackBanner() -> some View {
        safeAreaInset(edge: .top, spacing: 0) { WelcomeBackBanner() }
    }
}

/// "You already have an account, so we signed you in.": said once, at the
/// top of the first signed-in screen, for about four seconds, and read out
/// by VoiceOver. Never an alert.
private struct WelcomeBackBanner: View {
    @Environment(AuthStore.self) private var auth
    @State private var shown: String?

    var body: some View {
        ZStack {
            if let shown {
                BrutNotice(text: shown, tone: .info)
                    .background(Theme.bg, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 460)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .reportFrame("banner")
        .animation(Theme.ease ?? .easeInOut(duration: 0.3), value: shown)
        .onAppear(perform: take)
        .onChange(of: auth.welcomeBack) { _, _ in take() }
    }

    /// Taken from the store so it is said only once.
    private func take() {
        guard let message = auth.welcomeBack else { return }
        auth.welcomeBack = nil
        shown = message
        Task {
            // After the new screen has been announced, so that does not cut
            // this off.
            try? await Task.sleep(for: .milliseconds(600))
            AccessibilityNotification.Announcement(message).post()
            try? await Task.sleep(for: .milliseconds(3400))
            if shown == message { shown = nil }
        }
    }
}

#if DEBUG
/// Logs the intervals between display frames for a while, to measure
/// hitches without a screen recorder. Only when launched with
/// `FRAME_PROBE=1`.
@MainActor final class FrameProbe: NSObject {
    static let shared = FrameProbe()

    static func watchIfAsked(seconds: Double, label: String) {
        guard ProcessInfo.processInfo.environment["FRAME_PROBE"] == "1" else { return }
        shared.watch(seconds: seconds, label: label)
    }

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var until: CFTimeInterval = 0
    private var intervals: [Double] = []
    private var label = ""

    func watch(seconds: Double, label: String) {
        link?.invalidate()
        self.label = label
        intervals = []
        // From now, so a stall before the first frame counts too.
        last = CACurrentMediaTime()
        until = last + seconds
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        intervals.append(max(0, link.timestamp - last) * 1000)
        last = link.timestamp
        guard link.timestamp >= until else { return }
        link.invalidate()
        self.link = nil
        let worst = intervals.max() ?? 0
        let over = intervals.filter { $0 > 25 }.map { String(format: "%.0f", $0) }
        print("FRAMEPROBE \(label) frames=\(intervals.count) worst=\(String(format: "%.1f", worst))ms over25=\(over) first10=\(intervals.prefix(10).map { String(format: "%.0f", $0) })")
    }
}
#endif

struct LoadingScreen: View {
    var body: some View {
        ZStack {
            Atmosphere(mood: .dusk)
            // The app icon's wordmark, centred and sized like the launch
            // screen's, so opening the app continues from the icon tapped
            // without the logo jumping.
            Image("Logo")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 132)
                .reportFrame("launch.logo")
                .foregroundStyle(Theme.accent)
                .overlay(alignment: .bottom) {
                    ProgressView()
                        .tint(Theme.accent)
                        .offset(y: 56)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading Astrya")
                // The launch screen centres its image on the whole screen,
                // not the safe area: so does this.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
        }
    }
}
