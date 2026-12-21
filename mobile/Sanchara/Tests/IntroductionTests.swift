import AVFoundation
import XCTest
@testable import Sanchara

/// The first-run introduction's rules that do not need a screen or a device.
/// The audio session calls themselves (`IntroAudio.apply`, `release`) and the
/// keychain restore in `AuthStore.start()` need a device or an account.
final class IntroductionTests: XCTestCase {

    func testANewInstallSeesTheIntroduction() {
        XCTAssertTrue(RootView.showsIntro(seen: false, signedInBefore: false, hasError: false))
    }

    func testSeenOnceItNeverComesBack() {
        XCTAssertFalse(RootView.showsIntro(seen: true, signedInBefore: false, hasError: false))
    }

    func testAnExistingAccountGoesStraightToTheForm() {
        XCTAssertFalse(RootView.showsIntro(seen: false, signedInBefore: true, hasError: false))
    }

    func testAnErrorOnScreenGoesStraightToTheForm() {
        XCTAssertFalse(RootView.showsIntro(seen: false, signedInBefore: false, hasError: true))
    }

    func testMutedFilmMixesWithTheOwnersMusicAndSoundOnIsHeard() {
        XCTAssertEqual(IntroAudio.category(muted: true), .ambient)
        XCTAssertEqual(IntroAudio.category(muted: false), .playback)
    }

    // MARK: - The film

    /// Portrait, full length, with its score, and small enough to bundle.
    func testTheBundledFilmIsAPortraitFilmWithSound() async throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "AstryaIntro", withExtension: "mp4"))
        let bytes = try XCTUnwrap(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        XCTAssertLessThanOrEqual(bytes, 9_000_000)

        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, 26, accuracy: 0.05)

        let tracks = try await asset.loadTracks(withMediaType: .video)
        let video = try XCTUnwrap(tracks.first)
        let size = try await video.load(.naturalSize)
        let turn = try await video.load(.preferredTransform)
        let shown = size.applying(turn)
        XCTAssertEqual(abs(shown.width), 1080)
        XCTAssertEqual(abs(shown.height), 1920)

        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertFalse(audio.isEmpty)
    }
}
