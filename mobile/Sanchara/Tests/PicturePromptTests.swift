import XCTest
@testable import Sanchara

/// The full-screen "Choose your picture" step: when it shows, and what its
/// Save sends. Saving a picture must never change anything else.
@MainActor
final class PicturePromptTests: XCTestCase {

    private func details(
        first: String = "Asha", last: String = "Rao", avatar: String? = nil, timeKnown: Bool? = true,
        time: String = "18:00:00"
    ) -> BirthProfileDetails {
        BirthProfileDetails(
            firstName: first, lastName: last, birthDate: "1990-03-04", birthTime: time,
            placeName: "Pune, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata",
            avatarUrl: avatar, birthTimeKnown: timeKnown)
    }

    // MARK: the rule

    private func shows(
        signedIn: Bool = true, loaded: Bool = true, hasPicture: Bool = false, names: Bool = true,
        flag: ProfileStore.TimeFlag = .merged, finished: Bool = false
    ) -> Bool {
        PicturePrompt.shows(isSignedIn: signedIn, profileLoaded: loaded, hasPicture: hasPicture,
                            hasNames: names, timeFlag: flag, finishedThisLaunch: finished)
    }

    func testTheStepRule() {
        XCTAssertTrue(shows())
        XCTAssertFalse(shows(loaded: false), "while the profile is loading")
        XCTAssertFalse(shows(signedIn: false), "signed out")
        XCTAssertFalse(shows(hasPicture: true))
        XCTAssertFalse(shows(finished: true), "saved, or Continue for now: not again this launch")
        XCTAssertTrue(shows(finished: false), "the next launch starts unfinished")
    }

    func testTheStepWaitsForTheTimeKnownFlagAndNeverShowsWithoutIt() {
        XCTAssertFalse(shows(flag: .pending), "the flag is not merged yet")
        XCTAssertFalse(shows(flag: .unavailable), "the chart did not load")
    }

    func testTheStepIsNotForAnAccountTheServerWouldRefuse() {
        XCTAssertFalse(shows(names: false))
        XCTAssertTrue(PicturePrompt.hasNames(details()))
        XCTAssertFalse(PicturePrompt.hasNames(details(last: "")))
        XCTAssertFalse(PicturePrompt.hasNames(details(first: "  ")))
    }

    func testAProfileWithNoPictureIsOneThePromptCovers() {
        XCTAssertTrue(PicturePrompt.needsPicture(details()))
        XCTAssertTrue(PicturePrompt.needsPicture(details(avatar: "")))
        XCTAssertFalse(PicturePrompt.needsPicture(details(avatar: "https://example.com/a.jpg")))
    }

    // MARK: the screen SignedInView takes

    private func route(
        _ state: ProfileStore.State, _ details: BirthProfileDetails?, flag: ProfileStore.TimeFlag = .merged,
        finished: Bool = false, waitedTooLong: Bool = false
    ) -> PicturePrompt.Route {
        PicturePrompt.route(state: state, details: details, timeFlag: flag, finishedThisLaunch: finished,
                            waitedTooLong: waitedTooLong)
    }

    func testEveryStateOfTheProfileStoreHasARoute() {
        XCTAssertEqual(route(.loading, nil), .loading)
        XCTAssertEqual(route(.loading, details()), .loading, "cached details do not open the app early")
        XCTAssertEqual(route(.needsIntake, nil), .intake)
        XCTAssertEqual(route(.failed("x"), nil), .failed("x"))
        XCTAssertEqual(route(.ready, details(avatar: "https://example.com/a.jpg"), flag: .pending), .app,
                       "a person with a picture never waits")
        XCTAssertEqual(route(.ready, details()), .step)
        XCTAssertEqual(route(.ready, details(), flag: .pending), .loading, "no picture: wait for the flag, never flash the app")
        XCTAssertEqual(route(.ready, details(), flag: .unavailable), .app, "the chart failed: into the app")
        XCTAssertEqual(route(.ready, details(), finished: true), .app)
        XCTAssertEqual(route(.ready, details(last: "")), .app, "the profile editor is for this account")
        XCTAssertEqual(route(.ready, details(last: ""), flag: .pending), .app, "and it does not wait")
        XCTAssertEqual(route(.ready, nil), .app)
    }

    func testAChartThatIsSlowAtLaunchSendsThePersonIntoTheApp() {
        XCTAssertEqual(route(.ready, details(), flag: .pending, waitedTooLong: true), .app)
        XCTAssertEqual(route(.ready, details(), flag: .pending, waitedTooLong: false), .loading)
        XCTAssertEqual(PicturePrompt.chartWait, 8)
    }

    func testWaitingForAReloadGivesUpAfterTheLimitWithoutCancellingIt() async {
        var finished = false
        let start = Date()
        let completed = await PicturePrompt.waitUpTo(0.05) {
            try? await Task.sleep(for: .seconds(3))
            finished = true
        }
        XCTAssertFalse(completed)
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
        XCTAssertFalse(finished, "the reload itself is left to carry on")
        var quick = false
        let done = await PicturePrompt.waitUpTo(5) { quick = true }
        XCTAssertTrue(quick)
        XCTAssertTrue(done)
    }

    // MARK: once the app is shown, never the step this launch

    /// The route as `SignedInView` calls it: the latch decides "finished".
    private func route(_ launch: PicturePromptLaunch, _ account: String, _ details: BirthProfileDetails?,
                       flag: ProfileStore.TimeFlag) -> PicturePrompt.Route {
        PicturePrompt.route(state: .ready, details: details, timeFlag: flag,
                            finishedThisLaunch: launch.isSettled(account), waitedTooLong: false)
    }

    func testTheStepNeverComesAfterTheAppWasShown() {
        let launch = PicturePromptLaunch()
        XCTAssertEqual(route(launch, "a", details(), flag: .unavailable), .app)
        launch.appShown("a")
        XCTAssertEqual(route(launch, "a", details(), flag: .merged), .app, "the chart arrives late: the app stays")
    }

    func testANewLaunchStartsUnlatched() {
        let first = PicturePromptLaunch()
        first.appShown("a")
        XCTAssertEqual(route(PicturePromptLaunch(), "a", details(), flag: .merged), .step)
    }

    func testOneAccountsLatchIsNotAnothers() {
        let launch = PicturePromptLaunch()
        launch.appShown("a")
        XCTAssertEqual(route(launch, "b", details(), flag: .merged), .step)
    }

    func testAPictureRemovedLaterDoesNotBringTheStepBack() {
        let launch = PicturePromptLaunch()
        let withPicture = details(avatar: "https://example.com/a.jpg")
        XCTAssertEqual(route(launch, "a", withPicture, flag: .merged), .app)
        launch.appShown("a")
        XCTAssertEqual(route(launch, "a", details(), flag: .merged), .app)
    }

    func testNamesFilledInLaterDoNotBringTheStepBack() {
        let launch = PicturePromptLaunch()
        XCTAssertEqual(route(launch, "a", details(last: ""), flag: .merged), .app)
        launch.appShown("a")
        XCTAssertEqual(route(launch, "a", details(), flag: .merged), .app)
    }

    func testContinueForNowStaysAppAfterALaterReload() {
        let launch = PicturePromptLaunch()
        XCTAssertEqual(route(launch, "a", details(), flag: .merged), .step)
        launch.finish("a")
        XCTAssertEqual(route(launch, "a", details(), flag: .pending), .app)
        XCTAssertEqual(route(launch, "a", details(), flag: .merged), .app)
    }

    // MARK: an account the step cannot help

    private final class Memory: PictureRefusalMemory {
        private var ids: Set<String> = []
        func contains(_ account: String) -> Bool { ids.contains(account) }
        func insert(_ account: String) { ids.insert(account) }
    }

    func testAnAccountTheServerRefusedIsNotAskedAgain() {
        let memory = Memory()
        func routed(_ account: String) -> PicturePrompt.Route {
            PicturePrompt.route(state: .ready, details: details(), timeFlag: .merged, finishedThisLaunch: false,
                                waitedTooLong: false, refusedOnDevice: memory.contains(account))
        }
        XCTAssertEqual(routed("a"), .step)
        memory.insert("a")
        XCTAssertEqual(routed("a"), .app, "on later launches")
        XCTAssertEqual(routed("b"), .step, "another account is still asked")
        XCTAssertEqual(PicturePrompt.route(state: .ready, details: details(), timeFlag: .pending, finishedThisLaunch: false,
                                           waitedTooLong: false, refusedOnDevice: true), .app, "and does not wait")
    }

    func testTheRefusalMemoryLivesInUserDefaultsPerAccount() {
        let defaults = UserDefaults(suiteName: "PicturePromptTests-\(UUID().uuidString)")!
        let first = UserDefaultsPictureRefusals(defaults: defaults)
        XCTAssertFalse(first.contains("a"))
        first.insert("a")
        first.insert("b")
        let later = UserDefaultsPictureRefusals(defaults: defaults)
        XCTAssertTrue(later.contains("a"))
        XCTAssertTrue(later.contains("b"))
        XCTAssertFalse(later.contains("c"))
        XCTAssertEqual(Set(defaults.stringArray(forKey: UserDefaultsPictureRefusals.key) ?? []), ["a", "b"])
    }

    func testOnlyAServerRefusalCountsAsOne() {
        XCTAssertTrue(PicturePrompt.isRefusal(SancharaAPI.APIError.refused("no")))
        XCTAssertFalse(PicturePrompt.isRefusal(SancharaAPI.APIError.server("no")))
        XCTAssertFalse(PicturePrompt.isRefusal(SancharaAPI.APIError.unauthorized))
        XCTAssertFalse(PicturePrompt.isRefusal(SancharaAPI.APIError.unavailable))
        XCTAssertFalse(PicturePrompt.isRefusal(URLError(.timedOut)))
    }

    /// Only "what you sent is wrong" (400, 422) ends the step for the
    /// account; a passing 403, 404, 408, 409, 413 or 429 does not.
    func testOnlyA400OrA422FromTheSaveIsARefusal() {
        let body = Data(#"{"error":"no"}"#.utf8)
        for status in [400, 422] {
            XCTAssertTrue(PicturePrompt.isRefusal(SancharaAPI.saveError(status: status, body: body) ?? URLError(.unknown)), "\(status)")
        }
        for status in [403, 404, 408, 409, 413, 429, 401, 500, 503] {
            XCTAssertFalse(PicturePrompt.isRefusal(SancharaAPI.saveError(status: status, body: body) ?? URLError(.unknown)), "\(status)")
        }
        XCTAssertNil(SancharaAPI.saveError(status: 200, body: body))
        XCTAssertNil(SancharaAPI.saveError(status: 204, body: body))
    }

    /// Whatever the status, the person still reads the server's own words.
    func testARefusalStillShowsTheServersWords() {
        let body = #"{"error":"Missing required field: last_name"}"#
        XCTAssertEqual(PicturePrompt.failureMessage(SancharaAPI.APIError.refused(body)),
                       PicturePrompt.failureMessage(SancharaAPI.APIError.server(body)))
    }

    // MARK: a save the server accepted

    func testASavedPictureThatNeverArrivedIsAFailedSave() {
        XCTAssertEqual(PicturePrompt.outcome(reloadCompleted: true, details: details()), .notStored)
        XCTAssertEqual(PicturePrompt.outcome(reloadCompleted: true, details: details(avatar: "https://example.com/a.jpg")), .stored)
        XCTAssertEqual(PicturePrompt.outcome(reloadCompleted: false, details: details()), .unknown,
                       "a reload that did not finish in time: the person goes in")
    }

    func testNoAccountMeansNoStep() {
        let launch = PicturePromptLaunch()
        XCTAssertTrue(launch.isSettled(""), "an empty account id is never asked")
        XCTAssertEqual(route(launch, "", details(), flag: .merged), .app)
    }

    func testFinishedIsRememberedPerAccountAcrossARebuild() {
        let launch = PicturePromptLaunch()
        XCTAssertFalse(launch.isSettled("a"))
        launch.finish("a")
        XCTAssertTrue(launch.isSettled("a"))
        XCTAssertFalse(launch.isSettled("b"), "another account signing in is asked")
        XCTAssertTrue(PicturePromptLaunch.shared === PicturePromptLaunch.shared)
    }

    // MARK: what Save sends

    private func fields(_ input: BirthProfileInput) -> [String: String] {
        let body = String(decoding: input.multipartBody(boundary: "B"), as: UTF8.self)
        var out: [String: String] = [:]
        for part in body.components(separatedBy: "--B\r\n").dropFirst() {
            guard let name = part.range(of: "name=\""), let end = part[name.upperBound...].firstIndex(of: "\"") else { continue }
            let key = String(part[name.upperBound..<end])
            guard let split = part.range(of: "\r\n\r\n") else { continue }
            var value = String.UnicodeScalarView()
            for scalar in part[split.upperBound...].unicodeScalars { if scalar == "\r" { break }; value.append(scalar) }
            out[key] = String(value)
        }
        return out
    }

    func testSavingAPictureForAnUnknownTimeKeepsTheTimeUnknown() {
        let input = BirthProfileInput(keeping: details(timeKnown: false, time: "12:00:00"), photoJPEG: Data([1, 2, 3]))
        XCTAssertFalse(input.birthTimeKnown)
        let sent = fields(input)
        XCTAssertEqual(sent["birth_time_known"], "false")
        XCTAssertEqual(sent["birth_time"], "12:00")
        XCTAssertEqual(sent["birth_date"], "1990-03-04")
        XCTAssertEqual(sent["place_name"], "Pune, India")
        XCTAssertEqual(sent["first_name"], "Asha")
        XCTAssertEqual(sent["last_name"], "Rao")
        XCTAssertEqual(sent["timezone"], "Asia/Kolkata")
        XCTAssertEqual(sent["lat"], "18.52")
        XCTAssertEqual(sent["lng"], "73.86")
    }

    func testSavingAPictureForAKnownTimeKeepsItKnown() {
        let sent = fields(BirthProfileInput(keeping: details(timeKnown: true, time: "07:45:00"), photoJPEG: Data([1])))
        XCTAssertEqual(sent["birth_time_known"], "true")
        XCTAssertEqual(sent["birth_time"], "07:45")
    }

    func testNamesGoOutExactlyAsStored() {
        let doubled = "Mary  Anne"
        let decomposed = "Ame\u{301}lie"  // NFD
        let sent = fields(BirthProfileInput(keeping: details(first: doubled, last: decomposed), photoJPEG: Data([1])))
        XCTAssertEqual(sent["first_name"], doubled, "no whitespace clean-up")
        XCTAssertEqual(Array((sent["last_name"] ?? "").unicodeScalars), Array(decomposed.unicodeScalars), "no re-composition")
    }

    // MARK: why a save failed

    func testAServerMessageIsShownAsTheServerWroteIt() {
        let error = SancharaAPI.APIError.server(#"{"error":"Missing required field: last_name"}"#)
        XCTAssertEqual(PicturePrompt.failureMessage(error), "Missing required field: last_name")
    }

    func testNoConnectionATimeoutAndAServerFaultGetTheConnectionLine() {
        let line = L10n.string("Could not save your picture. Check your connection and try again.")
        XCTAssertEqual(PicturePrompt.failureMessage(URLError(.notConnectedToInternet)), line)
        XCTAssertEqual(PicturePrompt.failureMessage(URLError(.timedOut)), line)
        XCTAssertEqual(PicturePrompt.failureMessage(SancharaAPI.APIError.unavailable), line)
    }

    // MARK: the caption

    func testTheCaptionSaysChangeOnlyForAPhoto() {
        XCTAssertFalse(SancharaPhotoField.hasPhoto(preview: UIImage(), previewIsAvatar: true, existingURL: nil))
        XCTAssertTrue(SancharaPhotoField.hasPhoto(preview: UIImage(), previewIsAvatar: false, existingURL: nil))
        XCTAssertTrue(SancharaPhotoField.hasPhoto(preview: nil, previewIsAvatar: false, existingURL: URL(string: "https://example.com/a.jpg")))
        XCTAssertFalse(SancharaPhotoField.hasPhoto(preview: nil, previewIsAvatar: false, existingURL: nil))
    }
}
