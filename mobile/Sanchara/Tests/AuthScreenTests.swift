import SwiftUI
import XCTest
@testable import Sanchara

/// The sign-in / create-account screen is one screen: on every iPhone from
/// the SE up, in all three languages, both forms and both ways in, with an
/// error showing, nothing scrolls. Pictures go to `AUTH_SHOTS_DIR` when set.
@MainActor
final class AuthScreenTests: XCTestCase {

    /// A device's size and the safe area iOS gives it.
    private struct Phone {
        let name: String
        let size: CGSize
        let insets: EdgeInsets
    }

    private let se = Phone(name: "375x667", size: CGSize(width: 375, height: 667),
                           insets: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0))
    /// The tightest phone that still gets the full-size layout (an iPhone 13 mini).
    private let mini = Phone(name: "375x812", size: CGSize(width: 375, height: 812),
                             insets: EdgeInsets(top: 50, leading: 0, bottom: 34, trailing: 0))
    private let regular = Phone(name: "390x844", size: CGSize(width: 390, height: 844),
                                insets: EdgeInsets(top: 47, leading: 0, bottom: 34, trailing: 0))
    private let padPortrait = Phone(name: "ipad-portrait", size: CGSize(width: 820, height: 1180),
                                    insets: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0))
    private let padLandscape = Phone(name: "ipad-landscape", size: CGSize(width: 1180, height: 820),
                                     insets: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0))

    private var directory: URL? {
        ProcessInfo.processInfo.environment["AUTH_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
    }

    private var existingMessage: String {
        L10n.string("You already have an account with this email. Sign in with your password, or get a code by email.")
    }

    private func restoreAfterwards() {
        let start = AppLanguage.shared.code
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: "AppleLanguages")
        let method = defaults.object(forKey: "auth.method")
        let shared = UserDefaults(suiteName: ChartCache.appGroup)
        let mirror = shared?.object(forKey: AppLanguage.mirrorKey)
        addTeardownBlock {
            AppLanguage.shared.apply(code: start)
            defaults.set(before, forKey: "AppleLanguages")
            defaults.set(method, forKey: "auth.method")
            shared?.set(mirror, forKey: AppLanguage.mirrorKey)
        }
    }

    /// Where the screen's parts were laid out, as the screen reports them.
    private final class Frames {
        var all: [String: CGRect] = [:]
    }

    private struct Screen: View {
        @Namespace private var identity
        let mode: AuthView.Mode
        let store: AuthStore
        let email: String
        let frames: Frames
        var body: some View {
            AuthView(identity: identity, startingMode: mode, email: email)
                .environment(store)
                .onPreferenceChange(LaidOutFrames.self) { frames.all = $0 }
        }
    }

    /// Mounts the screen in a window of the device's size with the device's
    /// own safe area (the simulator's would be another device's). The
    /// keyboard's safe area still comes from the system.
    private func mount(_ phone: Phone, mode: AuthView.Mode, method: AuthView.Method, error: String?,
                       email: String = "", frames: Frames = Frames(), systemSafeArea: Bool = false) -> UIWindow {
        UserDefaults.standard.set(method.rawValue, forKey: "auth.method")
        let store = AuthStore()
        store.errorMessage = error
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        let screen = Screen(mode: mode, store: store, email: email, frames: frames)
            .environment(\.locale, AppLanguage.shared.locale)
            .environment(\.dynamicTypeSize, .large)
            .preferredColorScheme(.dark)
        let host: UIViewController
        if systemSafeArea {
            // This simulator's own screen and safe area, as the app gets them.
            window.frame = window.screen.bounds
            host = UIHostingController(rootView: screen)
        } else {
            window.frame = CGRect(origin: .zero, size: phone.size)
            let hosting = UIHostingController(rootView: screen.safeAreaPadding(phone.insets))
            hosting.safeAreaRegions = .keyboard
            host = hosting
        }
        window.rootViewController = host
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        return window
    }

    private func scrollViews(in view: UIView) -> [UIScrollView] {
        (view as? UIScrollView).map { [$0] } ?? [] + view.subviews.flatMap(scrollViews)
    }

    private func overflow(_ window: UIWindow) -> CGFloat {
        window.layoutIfNeeded()
        return scrollViews(in: window).map { $0.contentSize.height - $0.bounds.height }.max() ?? 0
    }

    private func shoot(_ window: UIWindow, _ name: String) throws {
        guard let directory else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try XCTUnwrap(image.pngData()).write(to: directory.appendingPathComponent(name))
    }

    func testEverythingFitsOnOneScreenWithoutScrolling() throws {
        restoreAfterwards()
        for code in ["en", "hi", "gu"] {
            AppLanguage.shared.apply(code: code)
            let error = existingMessage
            for phone in [se, mini, regular] {
                for mode in [AuthView.Mode.signUp, .signIn] {
                    for method in [AuthView.Method.email, .phone] {
                        let window = mount(phone, mode: mode, method: method, error: error)
                        let spill = overflow(window)
                        XCTAssertLessThanOrEqual(spill, 0.5, "\(code) \(phone.name) \(mode) \(method) spills \(spill) pt")
                        window.isHidden = true
                    }
                }
            }
        }
    }

    // MARK: - The keyboard

    private func textFields(in view: UIView) -> [UITextField] {
        (view as? UITextField).map { [$0] } ?? [] + view.subviews.flatMap(textFields)
    }

    /// Puts the cursor in the email field, so the system's own keyboard
    /// comes up and takes its height off the safe area.
    private func showKeyboard(in window: UIWindow) throws {
        let field = try XCTUnwrap(textFields(in: window).first, "the email field")
        field.becomeFirstResponder()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        window.layoutIfNeeded()
    }

    private func hideKeyboard(in window: UIWindow) {
        window.endEditing(true)
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))
    }

    /// Opening the keyboard must not shrink the logo, the title or the gaps:
    /// the layout is decided from the screen's height without the keyboard.
    /// What is under the keyboard can still be scrolled to.
    func testTheLayoutHoldsStillWhenTheKeyboardOpens() throws {
        restoreAfterwards()
        AppLanguage.shared.apply(code: "en")
        for mode in [AuthView.Mode.signUp, .signIn] {
            let frames = Frames()
            let window = mount(regular, mode: mode, method: .email, error: nil, frames: frames, systemSafeArea: true)
            let before = frames.all
            XCTAssertNotNil(before["logo"], "the screen reports where its parts are")
            let scroll = try XCTUnwrap(scrollViews(in: window).first)
            let root = try XCTUnwrap(window.rootViewController?.view)

            try showKeyboard(in: window)
            let keyboardTop = root.convert(root.keyboardLayoutGuide.layoutFrame, to: window).minY
            XCTAssertLessThan(keyboardTop, window.bounds.height - 200, "the keyboard came up (\(mode))")
            for (part, frame) in before where !part.hasPrefix("legal.") {
                let now = try XCTUnwrap(frames.all[part], part)
                // The focused field's underline thickens by a point; nothing else may change.
                XCTAssertEqual(now.height, frame.height, accuracy: 1.01, "\(mode) \(part) changed size with the keyboard")
                XCTAssertEqual(now.minY, frame.minY, accuracy: 0.5, "\(mode) \(part) moved with the keyboard")
            }
            // Everything under the keyboard is a scroll away: the scroll
            // view's visible area ends at the keyboard, and the content is as
            // tall as the screen without it.
            let visibleBottom = scroll.convert(scroll.bounds, to: window).maxY - scroll.adjustedContentInset.bottom
                + scroll.contentOffset.y - scroll.bounds.minY
            XCTAssertLessThanOrEqual(visibleBottom, keyboardTop + 1, "\(mode): the visible area ends above the keyboard")
            let legal = try XCTUnwrap(frames.all["legal"])
            XCTAssertGreaterThan(legal.maxY, keyboardTop, "\(mode): the legal line is under the keyboard, so this checks something")
            XCTAssertGreaterThan(scroll.contentSize.height + scroll.adjustedContentInset.top + scroll.adjustedContentInset.bottom,
                                 scroll.bounds.height + 1, "\(mode): the form can scroll while the keyboard is up")
            hideKeyboard(in: window)
            window.isHidden = true
        }
    }

    // MARK: - Spacing

    /// The space between the groups (title, fields, buttons, the legal line).
    private func gaps(_ frames: [String: CGRect]) throws -> [CGFloat] {
        let order = ["title", "fields", "buttons", "legal"]
        let rects = try order.map { try XCTUnwrap(frames[$0], $0) }
        return zip(rects, rects.dropFirst()).map { $1.minY - $0.maxY }
    }

    /// Spare height is shared out: each gap between groups gets the same, up
    /// to a cap, and the rest goes above and below the column, so a tall
    /// screen shows one centred block rather than a column with holes in it.
    func testSpareHeightIsSharedEvenlyAndCapped() throws {
        restoreAfterwards()
        AppLanguage.shared.apply(code: "en")
        for phone in [se, mini, regular, padPortrait, padLandscape] {
            for mode in [AuthView.Mode.signUp, .signIn] {
                for method in [AuthView.Method.email, .phone] {
                    let frames = Frames()
                    let window = mount(phone, mode: mode, method: method, error: nil, frames: frames)
                    let name = "\(phone.name) \(mode) \(method)"
                    let fit = AuthLayout(height: phone.size.height - phone.insets.top - phone.insets.bottom)
                    let between = try gaps(frames.all)
                    for gap in between {
                        XCTAssertLessThanOrEqual(gap, fit.maxGap + 0.5, "\(name): a gap of \(gap) pt")
                    }
                    if let widest = between.max(), let narrowest = between.min(), narrowest > fit.gap + 0.5 {
                        XCTAssertLessThanOrEqual(widest - narrowest, 1, "\(name): gaps \(between)")
                    }
                    let logo = try XCTUnwrap(frames.all["orbit"])
                    let legal = try XCTUnwrap(frames.all["legal"])
                    let above = logo.minY - phone.insets.top
                    let below = phone.size.height - phone.insets.bottom - legal.maxY
                    if between.allSatisfy({ $0 >= fit.maxGap - 0.5 }) {
                        XCTAssertLessThanOrEqual(abs(above - below), 40, "\(name): \(above) above, \(below) below")
                    }
                    window.isHidden = true
                }
            }
        }
    }

    /// The orbit's planet rises a little above the orbit's own frame; on an
    /// SE it must still clear the status bar.
    func testTheLogoGroupClearsTheStatusBar() throws {
        restoreAfterwards()
        AppLanguage.shared.apply(code: "en")
        for phone in [se, mini, regular] {
            let frames = Frames()
            let window = mount(phone, mode: .signUp, method: .email, error: existingMessage, frames: frames)
            let orbit = try XCTUnwrap(frames.all["orbit"])
            let planetTop = orbit.minY - OrbitDecoration.overhang(in: orbit.size)
            XCTAssertGreaterThanOrEqual(planetTop, phone.insets.top + 4, "\(phone.name): the planet sits at \(planetTop)")
            window.isHidden = true
        }
    }

    // MARK: - The legal line

    /// Terms and Privacy are each a 44-point-tall target, in every language.
    func testTheLegalLinksAreFullSizeTargets() throws {
        restoreAfterwards()
        for code in ["en", "hi", "gu"] {
            AppLanguage.shared.apply(code: code)
            for phone in [se, regular] {
                let frames = Frames()
                let window = mount(phone, mode: .signUp, method: .email, error: nil, frames: frames)
                for page in ["legal.terms", "legal.privacy"] {
                    let target = try XCTUnwrap(frames.all[page], "\(code) \(phone.name) \(page)")
                    XCTAssertGreaterThanOrEqual(target.height, 44, "\(code) \(phone.name) \(page)")
                    XCTAssertGreaterThanOrEqual(target.width, 30, "\(code) \(phone.name) \(page)")
                    XCTAssertLessThanOrEqual(target.maxX, phone.size.width, "\(code) \(phone.name) \(page)")
                }
                window.isHidden = true
            }
        }
    }

    /// The sentence is cut at its links, in the order the language puts them.
    func testTheLegalSentenceIsCutAtItsLinks() {
        let parts = AuthView.legalParts(
            "By continuing, you agree to the [Terms of use](\(LegalPage.terms.url.absoluteString)) and [Privacy policy](\(LegalPage.privacy.url.absoluteString)).")
        XCTAssertEqual(parts.map(\.text), ["By continuing, you agree to the ", "Terms of use", " and ", "Privacy policy", "."])
        XCTAssertEqual(parts.map(\.page), [nil, .terms, nil, .privacy, nil])
        let hindi = AuthView.legalParts(
            "जारी रखकर, आप [गोपनीयता नीति](\(LegalPage.privacy.url.absoluteString)) और [उपयोग की शर्तें](\(LegalPage.terms.url.absoluteString)) से सहमत हैं।")
        XCTAssertEqual(hindi.compactMap(\.page), [.privacy, .terms])
    }

    // MARK: - After an automatic sign-in

    private struct Signed: View {
        let store: AuthStore
        let frames: Frames
        var body: some View {
            Text("Choose your picture")
                .font(.system(.largeTitle, design: .serif))
                .reportFrame("content")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, 24)
                .welcomeBackBanner()
                .environment(store)
                .onPreferenceChange(LaidOutFrames.self) { frames.all = $0 }
        }
    }

    /// The "signed you in" banner sits above the screen's own content and
    /// pushes it down while it shows; it never covers the title.
    func testTheWelcomeBannerNeverCoversTheTitle() throws {
        restoreAfterwards()
        AppLanguage.shared.apply(code: "en")
        let store = AuthStore()
        store.welcomeBack = L10n.string("You already have an account, so we signed you in.")
        let frames = Frames()
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        window.frame = CGRect(origin: .zero, size: regular.size)
        let host = UIHostingController(rootView: Signed(store: store, frames: frames)
            .safeAreaPadding(regular.insets).preferredColorScheme(.dark))
        host.safeAreaRegions = []
        window.rootViewController = host
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        let banner = try XCTUnwrap(frames.all["banner"])
        let title = try XCTUnwrap(frames.all["content"])
        XCTAssertGreaterThanOrEqual(banner.minY, regular.insets.top, "inside the safe area")
        XCTAssertGreaterThanOrEqual(title.minY + 0.5, banner.maxY, "the title starts below the banner")
        window.isHidden = true
    }

    // MARK: - Pictures

    private func shootSigned<V: View>(_ name: String, _ content: V) throws {
        let store = AuthStore()
        store.welcomeBack = L10n.string("You already have an account, so we signed you in.")
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        window.frame = window.screen.bounds
        window.rootViewController = UIHostingController(rootView: content
            .welcomeBackBanner()
            .environment(store)
            .environment(\.locale, AppLanguage.shared.locale)
            .preferredColorScheme(.dark))
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        try shoot(window, name)
        window.isHidden = true
    }

    func testWelcomeBannerShots() throws {
        try XCTSkipIf(directory == nil, "set AUTH_SHOTS_DIR to write the pictures")
        restoreAfterwards()
        AppLanguage.shared.apply(code: "en")
        try shootSigned("banner-over-picture-step.png", ChoosePictureView(profile: ProfileStore()) {})
        // The tabs' first-run tour would cover everything; seen here, as it
        // would be for an account that already has one.
        let tour = UserDefaults.standard.object(forKey: WelcomeTour.key)
        defer { UserDefaults.standard.set(tour, forKey: WelcomeTour.key) }
        UserDefaults.standard.set(true, forKey: WelcomeTour.key)
        try shootSigned("banner-over-tabs.png", MainTabView(profile: ProfileStore()))
    }

    func testSignInScreenShots() throws {
        try XCTSkipIf(directory == nil, "set AUTH_SHOTS_DIR to write the pictures")
        restoreAfterwards()
        AppLanguage.shared.apply(code: "en")
        for phone in [se, mini, regular] {
            for (mode, name) in [(AuthView.Mode.signUp, "signup"), (.signIn, "signin")] {
                let window = mount(phone, mode: mode, method: .email, error: nil)
                try shoot(window, "\(name)-\(phone.name)-en.png")
                window.isHidden = true
            }
        }
        for phone in [padPortrait, padLandscape] {
            let window = mount(phone, mode: .signUp, method: .email, error: nil)
            try shoot(window, "signup-\(phone.name)-en.png")
            window.isHidden = true
        }
        let phoneChosen = mount(se, mode: .signUp, method: .phone, error: nil)
        try shoot(phoneChosen, "signup-375x667-phone-en.png")
        phoneChosen.isHidden = true
        // Long after the entrance, so nothing is caught mid-animation.
        let existing = mount(se, mode: .signIn, method: .email, error: existingMessage,
                             email: "maya@example.com")
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        try shoot(existing, "signin-375x667-existing-en.png")
        existing.isHidden = true
        for code in ["hi", "gu"] {
            AppLanguage.shared.apply(code: code)
            let window = mount(se, mode: .signUp, method: .email, error: nil)
            try shoot(window, "signup-375x667-\(code).png")
            window.isHidden = true
        }
    }
}
