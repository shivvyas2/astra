import AVFoundation
import SwiftUI
import XCTest
@testable import Sanchara

/// Pictures of the introduction and the sign-in screen, for looking at.
/// Writes PNGs into `INTRO_SHOTS_DIR` and does nothing without it. The
/// simulator draws a player blank in a snapshot, so each picture is given
/// the film's own frame at that second.
@MainActor
final class IntroShotsTests: XCTestCase {

    private var directory: URL? {
        ProcessInfo.processInfo.environment["INTRO_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
    }

    /// A normal run reports these as skipped rather than passed.
    private func skipUnlessShooting() throws {
        try XCTSkipIf(directory == nil, "set INTRO_SHOTS_DIR to write the pictures")
    }

    private func restoreLanguageAfterwards() {
        let start = AppLanguage.shared.code
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: "AppleLanguages")
        let shared = UserDefaults(suiteName: ChartCache.appGroup)
        let mirror = shared?.object(forKey: AppLanguage.mirrorKey)
        addTeardownBlock {
            AppLanguage.shared.apply(code: start)
            defaults.set(before, forKey: "AppleLanguages")
            shared?.set(mirror, forKey: AppLanguage.mirrorKey)
        }
    }

    /// The film's frame at a second. Read off the main actor and waited for,
    /// so the test itself stays synchronous: SwiftUI's appearance callbacks
    /// and animations only run while a synchronous test spins the run loop.
    private func frame(at seconds: Double) throws -> UIImage {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "AstryaIntro", withExtension: "mp4"))
        let done = expectation(description: "frame")
        nonisolated(unsafe) var picture: CGImage?
        Task.detached {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            picture = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
            done.fulfill()
        }
        wait(for: [done], timeout: 20)
        return UIImage(cgImage: try XCTUnwrap(picture))
    }

    private func shoot<V: View>(_ name: String, width: CGFloat, height: CGFloat, wait: Double = 0.9, _ view: V) throws {
        let directory = try XCTUnwrap(directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.rootViewController = UIHostingController(
            rootView: view.environment(\.locale, AppLanguage.shared.locale).preferredColorScheme(.dark))
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        try XCTUnwrap(image.pngData()).write(to: directory.appendingPathComponent(name))
    }

    private struct Intro: View {
        @Namespace private var identity
        let frame: UIImage
        let time: Double
        var body: some View {
            AstryaIntroView(identity: identity, still: (frame, time)) {}
        }
    }

    private func intro(_ name: String, at seconds: Double, width: CGFloat, height: CGFloat) throws {
        let still = try frame(at: seconds)
        try shoot(name, width: width, height: height, Intro(frame: still, time: seconds))
    }

    func testIntroductionShots() throws {
        try skipUnlessShooting()
        restoreLanguageAfterwards()
        AppLanguage.shared.apply(code: "en")
        for (chapter, seconds) in [(1, 4.5), (2, 9.0), (3, 15.0), (4, 20.0)] {
            try intro("intro-ch\(chapter)-390-en.png", at: seconds, width: 390, height: 844)
        }
        try intro("intro-ch1-375x667-en.png", at: 4.5, width: 375, height: 667)
        try intro("intro-ch2-ipad-portrait-en.png", at: 9.0, width: 820, height: 1180)
        try intro("intro-ch3-ipad-landscape-en.png", at: 15.0, width: 1180, height: 820)
        try intro("intro-logo-390.png", at: 25.7, width: 390, height: 844)
        for code in ["hi", "gu"] {
            AppLanguage.shared.apply(code: code)
            try intro("intro-ch2-390-\(code).png", at: 9.0, width: 390, height: 844)
        }
    }

    private struct SignIn: View {
        @Namespace private var identity
        var body: some View { AuthView(identity: identity, entrance: true).environment(AuthStore()) }
    }

    func testSignInMidEntranceShot() throws {
        try skipUnlessShooting()
        restoreLanguageAfterwards()
        AppLanguage.shared.apply(code: "en")
        try shoot("signin-mid-entrance-390.png", width: 390, height: 844, wait: 0.36, SignIn())
    }
}
