import UIKit
import XCTest
@testable import Sanchara

/// What the sign-up form does today: the name check, the confirmation switch
/// and the three built-in avatars. These describe the behaviour; where the
/// phone and the server differ, the test says what the phone does.
@MainActor
final class SignUpFormTests: XCTestCase {

    private let pune = GeoResult(name: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata", country: "IN")

    private func details(first: String, last: String) -> BirthProfileDetails {
        BirthProfileDetails(
            firstName: first, lastName: last, birthDate: "1990-03-04", birthTime: "18:00:00",
            placeName: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata",
            avatarUrl: nil, birthTimeKnown: true
        )
    }

    private func filledForm(first: String = "Asha", last: String = "Rao") -> IntakeStore {
        let form = IntakeStore()
        form.firstName = first
        form.lastName = last
        form.place = pune
        return form
    }

    // MARK: the name check

    func testOrdinaryNamesPassInThreeScripts() {
        for name in ["Asha", "Rao", "Mary-Anne", "O'Brien", "D'Souza", "Md. Rahim", "आशा", "शर्मा", "આશા", "પટેલ", "Li"] {
            XCTAssertTrue(IntakeStore.validName(name, first: true), name)
            XCTAssertTrue(IntakeStore.validName(name, first: false), name)
        }
    }

    func testASingleLetterLastNamePassesButNotAFirstName() {
        XCTAssertTrue(IntakeStore.validName("R", first: false))
        XCTAssertFalse(IntakeStore.validName("R", first: true))
        XCTAssertTrue(IntakeStore.validName("अ", first: true), "one letter is allowed outside Latin")
    }

    func testRefusesDigitsAddressesAndPlaceholders() {
        for name in ["Asha2", "123", "asha.com", "www.asha", "Asha@home", "Asha_Rao", "😀", ""] {
            XCTAssertFalse(IntakeStore.validName(name, first: true), name)
        }
        for name in ["test", "Test", "TESTING", "asdf", "qwerty", "null", "Anonymous", "firstname"] {
            XCTAssertFalse(IntakeStore.validName(name, first: true), name)
        }
        for name in ["tester", "user", "admin", "name"] {
            XCTAssertFalse(IntakeStore.validName(name, first: true), name)
            XCTAssertTrue(IntakeStore.validName(name, first: false), "\(name) is only refused as a first name")
        }
    }

    func testRefusesRepeatedLettersTooLongAndHangulFillers() {
        XCTAssertFalse(IntakeStore.validName("Aaaaa", first: true))
        XCTAssertTrue(IntakeStore.validName("Aaa", first: true))
        XCTAssertFalse(IntakeStore.validName(String(repeating: "Ab", count: 21), first: true), "41 characters")
        XCTAssertTrue(IntakeStore.validName(String(repeating: "Ab", count: 20), first: true), "40 characters")
        XCTAssertFalse(IntakeStore.validName("As\u{3164}ha", first: true))
    }

    func testCleanNameTrimsCollapsesAndComposes() {
        XCTAssertEqual(IntakeStore.cleanName("  Asha \t  Rao\n"), "Asha Rao")
        XCTAssertEqual(IntakeStore.cleanName("Jose\u{0301}"), "Jos\u{00E9}")
    }

    func testNamesValidNeedsBothNamesOnANewProfile() {
        XCTAssertTrue(filledForm().namesValid)
        XCTAssertFalse(filledForm(first: "Test").namesValid)
        XCTAssertFalse(filledForm(last: "Rao9").namesValid)
        XCTAssertFalse(filledForm(last: "").namesValid, "an empty last name is not valid on its own")
    }

    func testAnUnchangedStoredNameStillSavesWhenEditing() {
        let form = IntakeStore()
        form.prefill(from: details(first: "Test", last: "Rao9"))
        XCTAssertTrue(form.namesValid, "a name saved before the check is kept as it is")
        form.confirmed = false
        XCTAssertTrue(form.canSave, "editing needs no confirmation")
        form.firstName = "Tester"
        XCTAssertFalse(form.namesValid, "a changed name is checked")
        form.firstName = "Asha"
        XCTAssertTrue(form.namesValid, "the last name still equals the stored one, so it is not checked")
        form.lastName = "Rao8"
        XCTAssertFalse(form.namesValid)
    }

    // MARK: where the phone and the server rule differ (characterisation only)

    func testPhoneRefusesLastNamesThatTheServerAccepts() {
        // The server refuses placeholders as a first name only.
        for name in ["Null", "Unknown", "Test", "lastname"] {
            XCTAssertFalse(IntakeStore.validName(name, first: false), name)
        }
        XCTAssertFalse(IntakeStore.validName("Lastname", first: true), "the server does not list this word at all")
    }

    func testPhoneAddressRuleIsLooserAndStricterThanTheServers() {
        XCTAssertFalse(IntakeStore.validName("Asha.com.au", first: true), "the phone refuses; the server only looks at a word's end")
        XCTAssertFalse(IntakeStore.validName("Awww.Rao", first: false), "the phone looks for www. anywhere; the server at a word's start")
    }

    func testPhoneRefusesACurlyApostropheThatTheServerAccepts() {
        // The pattern lists U+2019 and the server's does too, but on the phone
        // the pattern never matches it (the straight apostrophe works). Smart
        // punctuation on the keyboard types the curly one.
        XCTAssertTrue(IntakeStore.validName("D'Souza", first: false))
        XCTAssertFalse(IntakeStore.validName("D\u{2019}Souza", first: false))
        XCTAssertFalse(IntakeStore.validName("O\u{2019}Neil", first: true))
    }

    func testPhoneDoesNotCheckWhereJoinersSit() {
        // The server refuses a joiner inside Latin, Greek or Cyrillic text.
        XCTAssertTrue(IntakeStore.validName("Te\u{200D}st", first: true))
    }

    // MARK: canSave and the confirmation

    func testANewProfileNeedsTheConfirmation() {
        let form = filledForm()
        XCTAssertTrue(form.isComplete)
        XCTAssertFalse(form.canSave)
        form.confirmed = true
        XCTAssertTrue(form.canSave)
    }

    func testCanSaveNeedsValidNamesAndNoPhotoLoading() {
        let form = filledForm(first: "Test")
        form.confirmed = true
        XCTAssertFalse(form.canSave)
        form.firstName = "Asha"
        XCTAssertTrue(form.canSave)
        form.isLoadingPhoto = true
        XCTAssertFalse(form.canSave)
    }

    func testEveryReviewedFieldChangesTheReviewFingerprint() {
        // The view clears `confirmed` whenever `reviewFields` changes.
        let form = filledForm()
        let start = form.reviewFields
        form.firstName = "Asha2"
        XCTAssertNotEqual(form.reviewFields, start)
        form.firstName = "Asha"
        XCTAssertEqual(form.reviewFields, start)

        let edits: [(IntakeStore) -> Void] = [
            { $0.lastName = "Rao2" },
            { $0.birthDate = $0.birthDate.addingTimeInterval(86_400) },
            { $0.birthTime = $0.birthTime.addingTimeInterval(3_600) },
            { $0.birthTimeKnown.toggle() },
            { $0.approxTime = ApproxTime.allCases.first },
            { $0.place = GeoResult(name: "Surat, India", lat: 21.17, lng: 72.83, timezone: "Asia/Kolkata", country: "IN") },
        ]
        for edit in edits {
            let other = filledForm()
            let before = other.reviewFields
            edit(other)
            XCTAssertNotEqual(other.reviewFields, before)
        }
    }

    func testChoosingAnAvatarDoesNotChangeTheReviewFingerprint() {
        let form = filledForm()
        let start = form.reviewFields
        form.choose(.sun)
        XCTAssertEqual(form.reviewFields, start, "the photo is not one of the reviewed fields")
    }

    // MARK: the avatars

    func testChoosingAnAvatarSetsThePhotoThatIsUploaded() throws {
        let form = filledForm()
        XCTAssertNil(form.photoJPEG)
        form.choose(.moon)
        XCTAssertEqual(form.avatar, .moon)
        XCTAssertNotNil(form.photoPreview)
        let jpeg = try XCTUnwrap(form.photoJPEG)
        XCTAssertNotNil(UIImage(data: jpeg))
        form.choose(.planet)
        XCTAssertEqual(form.avatar, .planet)
        XCTAssertNotEqual(form.photoJPEG, jpeg, "a different avatar is a different picture")
    }

    func testUndoSelectionClearsTheAvatarAndThePhoto() {
        let form = filledForm()
        form.choose(.sun)
        form.errorMessage = "old"
        form.choose(nil)
        XCTAssertNil(form.avatar)
        XCTAssertNil(form.photoPreview)
        XCTAssertNil(form.photoJPEG, "nothing is uploaded, so an edit keeps the photo already on the profile")
        XCTAssertNil(form.errorMessage)
    }

    func testChoosingAnAvatarClearsAPickedPhotoItem() {
        let form = filledForm()
        form.choose(.sun)
        XCTAssertNil(form.photoItem)
    }

    func testTheThreeAvatarsHaveLabelsAndSquareImages() {
        XCTAssertEqual(SkyAvatar.allCases.count, 3)
        for avatar in SkyAvatar.allCases {
            XCTAssertFalse(avatar.label.isEmpty)
            XCTAssertEqual(avatar.image.size.width, avatar.image.size.height)
        }
    }
}
