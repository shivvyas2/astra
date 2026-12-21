import UIKit
import XCTest
@testable import Sanchara

/// What the sign-up form does today: the name check, the confirmation switch
/// and the three built-in avatars. These describe the behaviour; where the
/// phone and the server differ, the test says what the phone does.
@MainActor
final class SignUpFormTests: XCTestCase {

    private let pune = GeoResult(name: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata", country: "IN")

    private func details(first: String, last: String, avatar: String? = nil) -> BirthProfileDetails {
        BirthProfileDetails(
            firstName: first, lastName: last, birthDate: "1990-03-04", birthTime: "18:00:00",
            placeName: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata",
            avatarUrl: avatar, birthTimeKnown: true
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

    func testTheNameMessageShowsAsSoonAsAFilledNameIsInvalid() {
        let form = IntakeStore()
        XCTAssertFalse(form.namesNeedAttention, "nothing typed yet")
        form.firstName = "Test"
        XCTAssertTrue(form.namesNeedAttention, "an invalid first name, last name still empty")
        form.firstName = "Asha"
        XCTAssertFalse(form.namesNeedAttention, "a valid first name with the last name still empty is only incomplete")
        form.lastName = "Rao9"
        XCTAssertTrue(form.namesNeedAttention)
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

    // MARK: the server's rule is the reference

    private enum Part { case first, last }

    /// Each row's answer comes from running the server's `checkName`
    /// (lib/profiles/name.ts) on the same text. The phone must never refuse
    /// what the server accepts.
    private let serverTable: [(String, Part, Bool)] = [
        ("Asha", .first, true),
        ("Rao", .last, true),
        ("Mary-Anne", .first, true),
        ("O'Brien", .last, true),
        ("D\u{2019}Souza", .last, true),
        ("O\u{2019}Neil", .first, true),
        ("Md. Rahim", .first, true),
        ("Dr.Asha", .first, true),
        ("S.P.Balu", .last, true),
        ("R", .last, true),
        ("R", .first, false),
        ("\u{905}", .first, true),
        ("Li", .first, true),
        ("\u{906}\u{936}\u{93E}", .first, true),
        ("\u{936}\u{930}\u{94D}\u{92E}\u{93E}", .last, true),
        ("\u{930}\u{93E}\u{91C}\u{947}\u{936} \u{915}\u{941}\u{92E}\u{93E}\u{930}", .first, true),
        ("\u{915}\u{94D}\u{937}\u{93F}\u{924}\u{93F}\u{91C}", .first, true),
        ("\u{A86}\u{AB6}\u{ABE}", .first, true),
        ("\u{AAA}\u{A9F}\u{AC7}\u{AB2}", .last, true),
        ("\u{A9C}\u{AAF}\u{AB6}\u{ACD}\u{AB0}\u{AC0}", .first, true),
        ("Null", .last, true),
        ("Unknown", .last, true),
        ("Test", .last, true),
        ("test", .first, false),
        ("Testing", .first, false),
        ("Tester", .first, false),
        ("Tester", .last, true),
        ("user", .first, false),
        ("User", .last, true),
        ("admin", .first, false),
        ("name", .first, false),
        ("Name", .last, true),
        ("Lastname", .first, true),
        ("lastname", .last, true),
        ("firstname", .first, false),
        ("Asdf", .first, false),
        ("qwerty", .first, false),
        ("Asha2", .first, false),
        ("123", .first, false),
        ("asha.com", .first, false),
        ("Asha.com.au", .first, true),
        ("Asha.Co-op", .last, true),
        ("www.asha", .first, false),
        ("Awww.Rao", .last, true),
        ("Asha Rao.in", .first, false),
        ("x.co", .last, true),
        ("mr.in-ho", .first, true),
        ("Aaaaa", .first, false),
        ("Aaa", .first, true),
        ("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", .first, false),
        ("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", .first, false),
        ("AbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAb", .last, true),
        ("AbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAbAb", .last, false),
        ("As\u{3164}ha", .first, false),
        ("As\u{115F}ha", .first, false),
        ("As\u{1160}ha", .last, false),
        ("As\u{FFA0}ha", .last, false),
        ("Asha\u{301}\u{301}\u{301}\u{301}\u{301}\u{301}", .first, true),
        ("Asha\u{301}\u{301}\u{301}\u{301}\u{301}\u{301}\u{301}", .first, true),
        ("Asha\u{1F600}", .first, false),
        ("Asha_Rao", .first, false),
        ("Asha@", .first, false),
        ("  Asha   Rao ", .first, true),
        ("Asha\u{A0}Rao", .first, true),
        ("Asha\u{FEFF}Rao", .first, false),
        ("\u{915}\u{94D}\u{200D}\u{937}", .first, true),
        ("Asha-", .first, true),
        ("-", .first, false),
        (".", .last, false),
        ("'", .first, false),
        ("\u{A86}\u{AB6}\u{ABE}2", .first, false),
    ]

    func testThePhoneAgreesWithTheServerOnEveryRow() {
        XCTAssertGreaterThanOrEqual(serverTable.count, 30)
        for (name, part, accepted) in serverTable {
            XCTAssertEqual(IntakeStore.validName(name, first: part == .first), accepted, "\(name.unicodeScalars.map { String($0.value, radix: 16) }) as \(part)")
        }
    }

    func testTheCurlyApostropheOfSmartPunctuationIsAccepted() {
        XCTAssertTrue(IntakeStore.validName("D\u{2019}Souza", first: false))
        XCTAssertTrue(IntakeStore.validName("O\u{2019}Neil", first: true))
        XCTAssertTrue(IntakeStore.validName("Md. Rahim", first: true))
    }

    func testAJoinerInsideLatinTextIsTheOneThingThePhoneStillAllows() {
        // The server refuses it; the phone has no script table to judge it
        // with, so it is looser (the server then says no).
        XCTAssertTrue(IntakeStore.validName("Te\u{200D}st", first: true))
    }

    func testAnEmptyNameIsNeverValid() {
        XCTAssertFalse(IntakeStore.validName("", first: false))
        XCTAssertFalse(IntakeStore.validName("   ", first: true))
    }

    // MARK: canSave and the confirmation

    func testANewProfileNeedsTheConfirmation() {
        let form = filledForm()
        form.choose(.sun)
        XCTAssertTrue(form.isComplete)
        XCTAssertFalse(form.canSave)
        form.confirmed = true
        XCTAssertTrue(form.canSave)
    }

    func testCanSaveNeedsValidNamesAndNoPhotoLoading() {
        let form = filledForm(first: "Test")
        form.choose(.sun)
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
        form.choose(.crescent)
        XCTAssertEqual(form.avatar, .crescent)
        XCTAssertNotNil(form.photoPreview)
        let jpeg = try XCTUnwrap(form.photoJPEG)
        let decoded = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(decoded.size.width, decoded.size.height, "square")
        XCTAssertLessThan(jpeg.count, 200_000)
        form.choose(.saturn)
        XCTAssertEqual(form.avatar, .saturn)
        XCTAssertNotEqual(form.photoJPEG, jpeg, "a different avatar is a different picture")
    }

    func testEveryAvatarMakesAnUploadableSquareJPEGUnder200KB() throws {
        for avatar in ProfileAvatar.allCases {
            let form = filledForm()
            form.choose(avatar)
            let jpeg = try XCTUnwrap(form.photoJPEG, "\(avatar)")
            let decoded = try XCTUnwrap(UIImage(data: jpeg), "\(avatar)")
            XCTAssertEqual(decoded.size.width, decoded.size.height, "\(avatar)")
            XCTAssertLessThan(jpeg.count, 200_000, "\(avatar)")
        }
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

    func testChoosingAnAvatarEndsAPhotoLoadThatNeverFinishes() {
        let form = filledForm()
        form.isLoadingPhoto = true
        form.choose(.sun)
        XCTAssertFalse(form.isLoadingPhoto, "a stuck photo must not lock the avatars")
    }

    // MARK: a picture is required

    func testANewProfileCannotBeSavedWithoutAPicture() {
        let form = filledForm()
        form.confirmed = true
        XCTAssertTrue(form.isComplete && form.namesValid)
        XCTAssertFalse(form.canSave)
        XCTAssertTrue(form.needsPicture, "the form says why")
        form.choose(.comet)
        XCTAssertTrue(form.canSave)
        XCTAssertFalse(form.needsPicture)
        form.choose(nil)
        XCTAssertFalse(form.canSave, "undo takes the picture away again")
    }

    func testThePictureLineWaitsUntilTheRestOfTheFormIsDone() {
        let form = filledForm()
        XCTAssertFalse(form.needsPicture, "not before the names, place and confirmation are done")
        form.confirmed = true
        XCTAssertTrue(form.needsPicture)
        form.firstName = "Asha2"
        XCTAssertFalse(form.needsPicture)
    }

    func testEditingAProfileThatHasAPictureDoesNotAskAgain() {
        let form = IntakeStore()
        form.prefill(from: details(first: "Asha", last: "Rao", avatar: "https://example.com/a.jpg"))
        XCTAssertTrue(form.canSave)
        XCTAssertFalse(form.needsPicture)
    }

    func testEditingAProfileWithoutOneIsNotBlocked() {
        let form = IntakeStore()
        form.prefill(from: details(first: "Asha", last: "Rao"))
        XCTAssertTrue(form.canSave, "the full-screen step asks, the edit form does not trap")
        XCTAssertFalse(form.needsPicture)
    }

    // MARK: the twelve avatars

    func testTwelveAvatarsInTheAgreedOrder() {
        XCTAssertEqual(ProfileAvatar.allCases.map(\.assetName), [
            "Avatar-Orbit", "Avatar-Crescent", "Avatar-Kundli", "Avatar-Rings", "Avatar-Wheel", "Avatar-Saturn",
            "Avatar-Sun", "Avatar-Phases", "Avatar-Comet", "Avatar-Constellation", "Avatar-Eclipse", "Avatar-Horizon",
        ])
    }

    func testEveryAvatarLoadsFromTheCatalogAt512BySquare() {
        for avatar in ProfileAvatar.allCases {
            let image = avatar.image
            XCTAssertEqual(image.size, CGSize(width: 512, height: 512), avatar.assetName)
            XCTAssertNotNil(image.cgImage, avatar.assetName)
            XCTAssertNotNil(UIImage(named: avatar.assetName), "\(avatar.assetName) is in the catalog")
        }
    }

    func testEveryAvatarHasALabelInThreeLanguages() {
        let expected: [(ProfileAvatar, [String])] = [
            (.orbit, ["Orbit", "ऑर्बिट", "ઓર્બિટ"]), (.crescent, ["Crescent", "चंद्रकला", "ચંદ્રકલા"]),
            (.kundli, ["Kundli", "कुंडली", "કુંડળી"]), (.rings, ["Rings", "छल्ले", "વલયો"]),
            (.wheel, ["Wheel", "चक्र", "ચક્ર"]), (.saturn, ["Saturn", "शनि", "શનિ"]),
            (.sun, ["Sun", "सूर्य", "સૂર્ય"]), (.phases, ["Phases", "कलाएँ", "કળાઓ"]),
            (.comet, ["Comet", "धूमकेतु", "ધૂમકેતુ"]), (.constellation, ["Constellation", "तारामंडल", "તારામંડળ"]),
            (.eclipse, ["Eclipse", "ग्रहण", "ગ્રહણ"]), (.horizon, ["Horizon", "क्षितिज", "ક્ષિતિજ"]),
        ]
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
        XCTAssertEqual(ProfileAvatar.allCases.count, 12)
        XCTAssertEqual(expected.map(\.0), ProfileAvatar.allCases)
        for (index, code) in ["en", "hi", "gu"].enumerated() {
            AppLanguage.shared.apply(code: code)
            for (avatar, words) in expected {
                XCTAssertEqual(avatar.label, words[index], "\(avatar) in \(code)")
            }
            XCTAssertFalse(L10n.string("avatar").isEmpty)
        }
        AppLanguage.shared.apply(code: "hi")
        XCTAssertEqual(L10n.string("avatar"), "अवतार")
    }

    // MARK: the full-screen step

    func testThePictureStepRule() {
        func shows(signedIn: Bool = true, loaded: Bool = true, hasPicture: Bool = false, finished: Bool = false) -> Bool {
            PicturePrompt.shows(isSignedIn: signedIn, profileLoaded: loaded, hasPicture: hasPicture, finishedThisLaunch: finished)
        }
        XCTAssertFalse(shows(loaded: false), "while the profile is loading")
        XCTAssertFalse(shows(signedIn: false), "signed out")
        XCTAssertFalse(shows(signedIn: false, loaded: false))
        XCTAssertFalse(shows(hasPicture: true))
        XCTAssertTrue(shows())
        XCTAssertFalse(shows(finished: true), "just saved, before the profile reloads")
        // Save failed, then "Continue for now": quiet for this launch, back on the next.
        XCTAssertFalse(shows(finished: true))
        XCTAssertTrue(shows(finished: false))
    }

    func testAProfileWithNoPictureIsOneThePromptCovers() {
        XCTAssertTrue(PicturePrompt.needsPicture(details(first: "Asha", last: "Rao")))
        XCTAssertTrue(PicturePrompt.needsPicture(details(first: "Asha", last: "Rao", avatar: "")))
        XCTAssertFalse(PicturePrompt.needsPicture(details(first: "Asha", last: "Rao", avatar: "https://example.com/a.jpg")))
    }

    func testTheStepCanSaveAnOldProfileThatHasNoLastName() {
        let form = PicturePrompt.form(for: details(first: "Asha", last: ""))
        form.choose(.horizon)
        XCTAssertTrue(form.canSave, "an account from before last names were required must not be stuck")
    }
}
