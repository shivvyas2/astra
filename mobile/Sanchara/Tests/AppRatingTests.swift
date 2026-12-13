import XCTest
@testable import Sanchara

/// The rating sheet is asked for once, and not before the 10th launch.
final class AppRatingTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "AppRatingTests")
        defaults.removePersistentDomain(forName: "AppRatingTests")
    }

    func testWaitsForTheTenthLaunch() {
        XCTAssertFalse(AppRating.shouldAsk(launches: 9, alreadyAsked: false))
        XCTAssertTrue(AppRating.shouldAsk(launches: 10, alreadyAsked: false))
        XCTAssertFalse(AppRating.shouldAsk(launches: 30, alreadyAsked: true))
    }

    func testAsksOnceThenNeverAgain() {
        for _ in 1...9 { AppRating.recordLaunch(in: defaults) }
        XCTAssertFalse(AppRating.takeTurnToAsk(in: defaults))

        AppRating.recordLaunch(in: defaults)
        XCTAssertTrue(AppRating.takeTurnToAsk(in: defaults))
        XCTAssertFalse(AppRating.takeTurnToAsk(in: defaults))

        AppRating.recordLaunch(in: defaults)
        XCTAssertFalse(AppRating.takeTurnToAsk(in: defaults))
    }

    /// Launch 10 spent signed out still gets its turn on launch 11.
    func testAMissedTurnCarriesOver() {
        for _ in 1...11 { AppRating.recordLaunch(in: defaults) }
        XCTAssertTrue(AppRating.takeTurnToAsk(in: defaults))
    }
}
