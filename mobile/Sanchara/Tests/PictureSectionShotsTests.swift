import SwiftUI
import XCTest
@testable import Sanchara

/// Pictures of the picture section, for looking at. Writes PNGs into
/// `AVATAR_SHOTS_DIR` and does nothing without it, so a normal run leaves no
/// files behind.
@MainActor
final class PictureSectionShotsTests: XCTestCase {

    private var directory: URL? {
        ProcessInfo.processInfo.environment["AVATAR_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
    }

    private let pune = GeoResult(name: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata", country: "IN")

    /// A normal run reports these as skipped rather than passed.
    private func skipUnlessShooting() throws {
        try XCTSkipIf(directory == nil, "set AVATAR_SHOTS_DIR to write the pictures")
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

    private func shoot<V: View>(_ name: String, width: CGFloat, height: CGFloat, _ view: V) throws {
        try skipUnlessShooting()
        let directory = try XCTUnwrap(directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.rootViewController = UIHostingController(
            rootView: view.environment(\.locale, AppLanguage.shared.locale).preferredColorScheme(.dark))
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        try XCTUnwrap(image.pngData()).write(to: directory.appendingPathComponent(name))
    }

    /// The section as the sign-up form lays it out: 24 points in from each side.
    private func section(_ form: IntakeStore) -> some View {
        ZStack(alignment: .topLeading) {
            Theme.bg
            PictureSection(picture: form.picture, title: L10n.string("Choose a photo or avatar"))
                .padding(.horizontal, 24).padding(.vertical, 24)
        }
    }

    func testPictureSectionShots() throws {
        try skipUnlessShooting()
        restoreLanguageAfterwards()
        for (code, suffix) in [("en", "en"), ("hi", "hi")] {
            AppLanguage.shared.apply(code: code)
            for width: CGFloat in [375, 320] {
                let none = IntakeStore()
                try shoot("section-none-\(Int(width))-\(suffix).png", width: width, height: 460, section(none))
                let chosen = IntakeStore()
                chosen.choose(.kundli)
                try shoot("section-chosen-\(Int(width))-\(suffix).png", width: width, height: 460, section(chosen))
                let last = IntakeStore()
                last.choose(.horizon)
                try shoot("section-last-\(Int(width))-\(suffix).png", width: width, height: 460, section(last))
            }
        }
    }

    func testChoosePictureStepShots() throws {
        try skipUnlessShooting()
        restoreLanguageAfterwards()
        let store = ProfileStore()
        let failed = L10n.string("Could not save your picture. Check your connection and try again.")
        AppLanguage.shared.apply(code: "en")
        try shoot("step-none-390.png", width: 390, height: 844, ChoosePictureView(profile: store) {}.environment(AuthStore()))
        try shoot("step-chosen-390.png", width: 390, height: 844, ChoosePictureView(profile: store, choice: .crescent) {}.environment(AuthStore()))
        try shoot("step-failed-390-en.png", width: 390, height: 844,
                  ChoosePictureView(profile: store, choice: .crescent, failure: failed) {}.environment(AuthStore()))
        AppLanguage.shared.apply(code: "hi")
        try shoot("step-failed-390-hi.png", width: 390, height: 844,
                  ChoosePictureView(profile: store, choice: .crescent, failure: L10n.string("Could not save your picture. Check your connection and try again.")) {}.environment(AuthStore()))
    }

    /// The sign-up form as far as its picture: complete, confirmed, none chosen.
    func testSignUpFormShots() throws {
        try skipUnlessShooting()
        restoreLanguageAfterwards()
        AppLanguage.shared.apply(code: "en")
        let form = IntakeStore()
        form.firstName = "Asha"; form.lastName = "Rao"; form.place = pune; form.confirmed = true
        try shoot("signup-no-picture-390.png", width: 390, height: 900, ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                PictureSection(picture: form.picture, title: L10n.string("Choose a photo or avatar"))
                if form.needsPicture {
                    Text("Choose a photo or an avatar to continue.").font(.brutBody(14)).foregroundStyle(Theme.ember)
                }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }.background(Theme.bg))
        let chosen = IntakeStore()
        chosen.choose(.crescent)
        try shoot("signup-avatar-chosen-390.png", width: 390, height: 600, section(chosen))
    }

    func testTodayWithTheSmallCardShot() throws {
        try skipUnlessShooting()
        restoreLanguageAfterwards()
        AppLanguage.shared.apply(code: "en")
        let details = BirthProfileDetails(
            firstName: "Asha", lastName: "Rao", birthDate: "1990-03-04", birthTime: "18:00:00",
            placeName: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata", avatarUrl: nil)
        try shoot("today-card-390.png", width: 390, height: 844,
                  InboxView(daily: DailyStore(), alerts: AlertsStore(), tab: .constant(.daily), onAsk: { _ in }, embedded: true)
                    .environment(\.accountDetails, details))
    }

    func testHeaderAvatarShot() throws {
        try skipUnlessShooting()
        let directory = try XCTUnwrap(directory)
        restoreLanguageAfterwards()
        AppLanguage.shared.apply(code: "en")
        let file = directory.appendingPathComponent("header-source.png")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try XCTUnwrap(ProfileAvatar.kundli.image.pngData()).write(to: file)
        let details = BirthProfileDetails(
            firstName: "Asha", lastName: "Rao", birthDate: "1990-03-04", birthTime: "18:00:00",
            placeName: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata", avatarUrl: file.absoluteString)
        try shoot("header-avatar.png", width: 390, height: 110, ZStack {
            Theme.bg
            HStack {
                Text("Today").font(.brutTitle(20)).foregroundStyle(Theme.fg)
                Spacer()
                AvatarBadge(details: details, size: 40)
            }.padding(.horizontal, 16)
        })
        try? FileManager.default.removeItem(at: file)
    }
}
