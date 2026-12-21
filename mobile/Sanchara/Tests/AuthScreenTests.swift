import SwiftUI
import XCTest
@testable import Sanchara

/// The sign-in / create-account screen is one screen: on every iPhone from
/// the SE up, in all three languages, both forms and both ways in, with an
/// error showing, nothing scrolls. Pictures go to `AUTH_SHOTS_DIR` when set.
@MainActor
final class AuthScreenTests: XCTestCase {

    /// A phone's size and the safe area iOS gives it.
    private struct Phone {
        let name: String
        let size: CGSize
        let insets: EdgeInsets
    }

    private let se = Phone(name: "375x667", size: CGSize(width: 375, height: 667),
                           insets: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0))
    private let regular = Phone(name: "390x844", size: CGSize(width: 390, height: 844),
                                insets: EdgeInsets(top: 47, leading: 0, bottom: 34, trailing: 0))

    private var directory: URL? {
        ProcessInfo.processInfo.environment["AUTH_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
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

    private struct Screen: View {
        @Namespace private var identity
        let mode: AuthView.Mode
        let store: AuthStore
        var body: some View {
            AuthView(identity: identity, startingMode: mode).environment(store)
        }
    }

    /// Mounts the screen in a window of the phone's size with the phone's own
    /// safe area (the simulator's would be another phone's).
    private func mount(_ phone: Phone, mode: AuthView.Mode, method: AuthView.Method, error: String?) -> UIWindow {
        UserDefaults.standard.set(method.rawValue, forKey: "auth.method")
        let store = AuthStore()
        store.errorMessage = error
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        window.frame = CGRect(origin: .zero, size: phone.size)
        let host = UIHostingController(rootView: Screen(mode: mode, store: store)
            .safeAreaPadding(phone.insets)
            .environment(\.locale, AppLanguage.shared.locale)
            .environment(\.dynamicTypeSize, .large)
            .preferredColorScheme(.dark))
        host.safeAreaRegions = []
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
            let error = L10n.string("You already have an account with this email. Enter your password, or get a code by email.")
            for phone in [se, regular] {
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

    func testSignInScreenShots() throws {
        try XCTSkipIf(directory == nil, "set AUTH_SHOTS_DIR to write the pictures")
        restoreAfterwards()
        AppLanguage.shared.apply(code: "en")
        for phone in [se, regular] {
            for (mode, name) in [(AuthView.Mode.signUp, "signup"), (.signIn, "signin")] {
                let window = mount(phone, mode: mode, method: .email, error: nil)
                try shoot(window, "\(name)-\(phone.name)-en.png")
                window.isHidden = true
            }
        }
        let phoneChosen = mount(se, mode: .signUp, method: .phone, error: nil)
        try shoot(phoneChosen, "signup-375x667-phone-en.png")
        phoneChosen.isHidden = true
        let existing = mount(se, mode: .signIn, method: .email,
                             error: L10n.string("You already have an account with this email. Enter your password, or get a code by email."))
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
