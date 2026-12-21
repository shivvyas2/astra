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
}
