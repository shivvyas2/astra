import AVFoundation
import XCTest
@testable import Sanchara

/// The first-run introduction's rules that do not need a screen or a device.
/// The audio session calls themselves (`IntroAudio.apply`, `release`) and the
/// keychain restore in `AuthStore.start()` need a device or an account.
final class IntroductionTests: XCTestCase {

    func testANewInstallSeesTheIntroduction() {
        XCTAssertTrue(RootView.showsIntro(seen: false, signedInBefore: false, hasError: false, reduceMotion: false))
    }

    func testSeenOnceItNeverComesBack() {
        XCTAssertFalse(RootView.showsIntro(seen: true, signedInBefore: false, hasError: false, reduceMotion: false))
    }

    func testAnExistingAccountGoesStraightToTheForm() {
        XCTAssertFalse(RootView.showsIntro(seen: false, signedInBefore: true, hasError: false, reduceMotion: false))
    }

    func testAnErrorOnScreenGoesStraightToTheForm() {
        XCTAssertFalse(RootView.showsIntro(seen: false, signedInBefore: false, hasError: true, reduceMotion: false))
    }

    func testReduceMotionGoesStraightToTheForm() {
        XCTAssertFalse(RootView.showsIntro(seen: false, signedInBefore: false, hasError: false, reduceMotion: true))
    }

    // MARK: - Sound

    /// Sound plays, mixed with everything else and silenced by the ringer
    /// switch; someone already listening to something keeps hearing only that.
    func testTheFilmIsHeardUnlessSomethingElseIsPlaying() {
        XCTAssertEqual(IntroAudio.plan(otherAudioPlaying: false), IntroAudio.Plan(category: .ambient, muted: false))
        XCTAssertEqual(IntroAudio.plan(otherAudioPlaying: true), IntroAudio.Plan(category: .ambient, muted: true))
    }

    // MARK: - Captions

    /// The README's chapters: 0, 6, 13 and 19 seconds; the last caption
    /// leaves with the scene, as the logo takes over.
    func testCaptionsCoverTheFilmUpToTheFadeWithNoGapOrOverlap() {
        let captions = IntroFilm.captions
        XCTAssertEqual(captions.map(\.start), [0, 6, 13, 19])
        XCTAssertEqual(captions.first?.start, 0)
        XCTAssertEqual(captions.last?.end, IntroFilm.sceneFade.lowerBound)
        XCTAssertEqual(IntroFilm.sceneFade.lowerBound, 23.7)
        for (one, next) in zip(captions, captions.dropFirst()) {
            XCTAssertEqual(one.end, next.start)
            XCTAssertLessThan(one.start, one.end)
        }
        XCTAssertEqual(IntroFilm.caption(at: 0)?.start, 0)
        XCTAssertEqual(IntroFilm.caption(at: 12.99)?.start, 6)
        XCTAssertEqual(IntroFilm.caption(at: 13)?.start, 13)
        XCTAssertNil(IntroFilm.caption(at: 23.7))
        XCTAssertTrue(captions.allSatisfy { !$0.label.isEmpty && !$0.headline.isEmpty && !$0.body.isEmpty })
    }

    // MARK: - Haptics

    func testTheCueListIsSortedAndInsideTheFilm() {
        let cues = IntroFilm.cues
        XCTAssertEqual(cues.map(\.time), cues.map(\.time).sorted())
        XCTAssertTrue(cues.allSatisfy { $0.time >= 0 && $0.time < IntroFilm.length })
        XCTAssertTrue(cues.allSatisfy { $0.intensity > 0 && $0.intensity <= 1 })
        for beat in [7.5, 10.5, 14.6, 16.8] {
            XCTAssertTrue(cues.contains { $0.time == beat && $0.kind == .firm }, "\(beat)")
        }
        XCTAssertTrue(cues.contains { $0.time == 19.0 && $0.kind == .swell(until: 21.4) })
        XCTAssertTrue(cues.contains { $0.time == 21.4 && $0.kind == .strong })
        if case .swell(let until) = cues.first(where: { $0.time == 19.0 })?.kind {
            XCTAssertLessThanOrEqual(until, IntroFilm.length)
        }
    }

    func testACueFiresOnceAsThePlayerReachesIt() {
        XCTAssertEqual(IntroFilm.due(after: 7.47, upTo: 7.51).map(\.time), [7.5])
        XCTAssertEqual(IntroFilm.due(after: 7.51, upTo: 7.55), [])
        XCTAssertEqual(IntroFilm.due(after: 7.0, upTo: 7.4), [])
    }

    /// A seek or a stall that jumps the clock never plays what it skipped.
    func testAJumpInTheClockFiresNothingLate() {
        XCTAssertEqual(IntroFilm.due(after: 6.0, upTo: 15.0), [])
        XCTAssertEqual(IntroFilm.due(after: 7.0, upTo: 7.8), [])
        XCTAssertEqual(IntroFilm.due(after: 20.0, upTo: 20.0), [])
        XCTAssertEqual(IntroFilm.due(after: 9.0, upTo: 8.0), [])
    }

    // MARK: - Fit

    func testAnUprightPhoneFillsTheScreen() {
        for size in [CGSize(width: 375, height: 667), CGSize(width: 390, height: 844), CGSize(width: 430, height: 932)] {
            XCTAssertEqual(IntroFilm.fit(size), .fill, "\(size)")
            let frame = IntroFilm.filmFrame(in: size)
            XCTAssertLessThanOrEqual(frame.minX, 0.5)
            XCTAssertLessThanOrEqual(frame.minY, 0.5)
            XCTAssertGreaterThanOrEqual(frame.maxX, size.width - 0.5)
            XCTAssertGreaterThanOrEqual(frame.maxY, size.height - 0.5)
        }
    }

    /// iPad, landscape and split view: the whole centre of the picture shows.
    func testOtherShapesShowTheWholeCentre() {
        for size in [CGSize(width: 768, height: 1024), CGSize(width: 1024, height: 768), CGSize(width: 1366, height: 1024),
                     CGSize(width: 320, height: 1024), CGSize(width: 667, height: 375)] {
            XCTAssertEqual(IntroFilm.fit(size), .whole, "\(size)")
            let action = IntroFilm.actionFrame(in: size)
            XCTAssertGreaterThanOrEqual(action.minX, -0.5, "\(size)")
            XCTAssertGreaterThanOrEqual(action.minY, -0.5, "\(size)")
            XCTAssertLessThanOrEqual(action.maxX, size.width + 0.5, "\(size)")
            XCTAssertLessThanOrEqual(action.maxY, size.height + 0.5, "\(size)")
            XCTAssertGreaterThan(action.width, min(size.width, size.height) * 0.6, "\(size)")
        }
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
