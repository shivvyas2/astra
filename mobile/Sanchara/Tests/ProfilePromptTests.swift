import XCTest
@testable import Sanchara

/// When to say a profile is incomplete: same boundaries as the web rule.
final class ProfilePromptTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60
    private var noPhoto: ProfileCompleteness { ProfileCompleteness(details: details(avatar: nil)) }

    private func details(avatar: String?) -> BirthProfileDetails {
        BirthProfileDetails(
            firstName: "Test", lastName: "Person", birthDate: "1990-01-01",
            birthTime: "10:00:00", placeName: "Pune", lat: 18.5, lng: 73.8,
            timezone: "Asia/Kolkata", avatarUrl: avatar)
    }

    func testShowsWithNoPhotoAndNeverDismissed() {
        XCTAssertTrue(ProfilePrompt.showsOnToday(noPhoto, dismissals: 0, lastDismissed: nil, now: now))
    }

    func testStaysQuiet13DaysAfterOneDismissal() {
        XCTAssertFalse(ProfilePrompt.showsOnToday(noPhoto, dismissals: 1, lastDismissed: now - 13 * day, now: now))
    }

    func testShowsAgain14DaysAfterOneDismissal() {
        XCTAssertTrue(ProfilePrompt.showsOnToday(noPhoto, dismissals: 1, lastDismissed: now - 14 * day, now: now))
    }

    func testNeverShowsAfterTwoDismissals() {
        XCTAssertFalse(ProfilePrompt.showsOnToday(noPhoto, dismissals: 2, lastDismissed: now - 365 * day, now: now))
    }

    func testNeverShowsWithAPhoto() {
        let withPhoto = ProfileCompleteness(details: details(avatar: "https://example.com/a.jpg"))
        XCTAssertTrue(withPhoto.isComplete)
        XCTAssertFalse(ProfilePrompt.showsOnToday(withPhoto, dismissals: 0, lastDismissed: nil, now: now))
    }

    func testEmptyPhotoAddressCountsAsMissingAndNilDetailsMissNothing() {
        XCTAssertEqual(ProfileCompleteness(details: details(avatar: "")).missing, [.photo])
        XCTAssertTrue(ProfileCompleteness(details: nil).isComplete)
    }

    func testPhotoPickerOpensOnceWhenAsked() {
        var gate = PhotoPickerOnOpen()
        XCTAssertTrue(gate.shouldOpen(requested: true))
    }

    func testPhotoPickerStaysClosedWhenNotAsked() {
        var gate = PhotoPickerOnOpen()
        XCTAssertFalse(gate.shouldOpen(requested: false))
    }

    func testPhotoPickerDoesNotOpenASecondTime() {
        var gate = PhotoPickerOnOpen()
        XCTAssertTrue(gate.shouldOpen(requested: true))
        XCTAssertFalse(gate.shouldOpen(requested: true))
    }

    func testRecordDismissalCountsAndStamps() {
        let defaults = UserDefaults(suiteName: "ProfilePromptTests")!
        defaults.removePersistentDomain(forName: "ProfilePromptTests")
        ProfilePrompt.recordDismissal(now: now, defaults: defaults)
        ProfilePrompt.recordDismissal(now: now + day, defaults: defaults)
        XCTAssertEqual(defaults.integer(forKey: ProfilePrompt.dismissalsKey), 2)
        XCTAssertEqual(defaults.object(forKey: ProfilePrompt.lastDismissedKey) as? Date, now + day)
    }
}
