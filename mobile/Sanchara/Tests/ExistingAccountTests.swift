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
}
