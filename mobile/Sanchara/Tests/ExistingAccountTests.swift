import XCTest
@testable import Sanchara

/// Creating an account with an email that already has one: the app tries to
/// sign in with the same details once, and decides from the two answers.
final class ExistingAccountTests: XCTestCase {

    func testANewAccountIsSignedInOrWaitsForItsCode() {
        XCTAssertEqual(AuthStore.afterSignUp(.created, signIn: nil), .signedIn)
        XCTAssertEqual(AuthStore.afterSignUp(.createdAwaitingCode, signIn: nil), .confirmEmail)
    }

    func testAFailedSignUpShowsItsOwnError() {
        XCTAssertEqual(AuthStore.afterSignUp(.failed("No connection."), signIn: nil), .error("No connection."))
    }

    func testAnExistingAccountWithTheSamePasswordIsSignedIn() {
        XCTAssertEqual(AuthStore.afterSignUp(.existingAccount, signIn: .signedIn), .signedInExisting)
    }

    func testAnExistingAccountWithAnotherPasswordIsAskedForIt() {
        XCTAssertEqual(AuthStore.afterSignUp(.existingAccount, signIn: .wrongPassword), .askForPassword)
    }

    func testAnExistingAccountNeverConfirmedGetsAFreshCode() {
        XCTAssertEqual(AuthStore.afterSignUp(.existingAccount, signIn: .unconfirmed), .confirmExisting)
    }

    /// No connection or a server fault on the second call: the ordinary error,
    /// still on Create account.
    func testAnyOtherProblemSigningInIsShownAsItIs() {
        XCTAssertEqual(AuthStore.afterSignUp(.existingAccount, signIn: .failed("The server had a problem.")),
                       .error("The server had a problem."))
    }

    /// Never tried (it should always be): ask for the password rather than guess.
    func testAnExistingAccountWithNoAttemptIsAskedForThePassword() {
        XCTAssertEqual(AuthStore.afterSignUp(.existingAccount, signIn: nil), .askForPassword)
    }

    func testSignInAnswersAreSortedByWhatTheyMean() {
        struct Failure: LocalizedError { let errorDescription: String? }
        XCTAssertEqual(AuthStore.signInResult(Failure(errorDescription: "Invalid login credentials")), .wrongPassword)
        XCTAssertEqual(AuthStore.signInResult(Failure(errorDescription: "Email not confirmed")), .unconfirmed)
        XCTAssertEqual(AuthStore.signInResult(URLError(.notConnectedToInternet)),
                       .failed(L10n.string("No connection. Check it and try again.")))
        XCTAssertEqual(AuthStore.signInResult(Failure(errorDescription: "Database error")), .failed("Database error"))
    }

    /// Only a missing connection says "no connection". A request the app
    /// called off says nothing; one that ran out of time says so.
    func testConnectionProblemsAreToldApart() {
        let offline = AuthStore.SignInResult.failed(L10n.string("No connection. Check it and try again."))
        for code: URLError.Code in [.notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
                                    .cannotFindHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff] {
            XCTAssertEqual(AuthStore.signInResult(URLError(code)), offline, "\(code)")
        }
        XCTAssertEqual(AuthStore.signInResult(URLError(.cancelled)), .cancelled)
        XCTAssertEqual(AuthStore.signInResult(CancellationError()), .cancelled)
        XCTAssertEqual(AuthStore.signInResult(URLError(.timedOut)),
                       .failed(L10n.string("That took too long. Try again.")))
        XCTAssertNotEqual(AuthStore.signInResult(URLError(.badServerResponse)), offline)
    }

    /// Any other network failure gets the app's plain message, not the
    /// system's wording for it.
    func testOtherNetworkFailuresSayTheUsualThing() {
        let usual = AuthStore.SignInResult.failed(L10n.string("Something went wrong. Please try again."))
        for code: URLError.Code in [.badServerResponse, .badURL, .cannotParseResponse, .secureConnectionFailed] {
            XCTAssertEqual(AuthStore.signInResult(URLError(code)), usual, "\(code)")
        }
    }

    /// Called off while checking the existing account: nothing to say, and
    /// the person stays where they are.
    func testACancelledSecondTryShowsNothing() {
        XCTAssertEqual(AuthStore.afterSignUp(.existingAccount, signIn: .cancelled), .stay)
    }

    /// True for an account with a password and for one made with Apple or a
    /// code (it has no password yet, and a code still works).
    func testTheExistingAccountMessageFitsEveryKindOfAccount() {
        XCTAssertEqual(AuthStore.existingAccountMessage,
                       L10n.string("You already have an account with this email. Sign in with your password, or get a code by email."))
    }
}
