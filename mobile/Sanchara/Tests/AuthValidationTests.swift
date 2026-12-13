import XCTest
@testable import Sanchara

/// Sign-up should catch a mistyped email or a too-short password before
/// spending a round trip on it.
final class AuthValidationTests: XCTestCase {

    func testAcceptsOrdinaryAddresses() {
        XCTAssertTrue(AuthStore.emailLooksValid("shiv@example.com"))
        XCTAssertTrue(AuthStore.emailLooksValid("first.last+tag@sub.example.co.in"))
    }

    func testRejectsMalformedAddresses() {
        XCTAssertFalse(AuthStore.emailLooksValid(""))
        XCTAssertFalse(AuthStore.emailLooksValid("shiv"))
        XCTAssertFalse(AuthStore.emailLooksValid("@example.com"))
        XCTAssertFalse(AuthStore.emailLooksValid("shiv@example"))
        XCTAssertFalse(AuthStore.emailLooksValid("shiv@example."))
        XCTAssertFalse(AuthStore.emailLooksValid("shiv @example.com"))
    }

    func testCodeNormalisationKeepsOnlyDigits() {
        // People paste codes with spaces, and mail clients wrap them in
        // punctuation; both should still sign in.
        XCTAssertEqual(AuthStore.normalizedCode("123 456"), "123456")
        XCTAssertEqual(AuthStore.normalizedCode("Code: 123-456."), "123456")
        XCTAssertEqual(AuthStore.normalizedCode("1234567890"), "123456", "never sends more than six digits")
        XCTAssertEqual(AuthStore.normalizedCode("abc"), "")
        XCTAssertEqual(AuthStore.normalizedCode(""), "")
    }

    func testAppleNonceIsRandomAndHashed() {
        let a = AppleSignIn.randomNonce()
        let b = AppleSignIn.randomNonce()
        XCTAssertEqual(a.count, 32)
        XCTAssertNotEqual(a, b, "a repeated nonce would defeat the point of sending one")
        // SHA-256 hex is always 64 characters, and must be stable for a value.
        XCTAssertEqual(AppleSignIn.sha256(a).count, 64)
        XCTAssertEqual(AppleSignIn.sha256(a), AppleSignIn.sha256(a))
        XCTAssertNotEqual(AppleSignIn.sha256(a), AppleSignIn.sha256(b))
    }

    func testAMadeUpUserMeansTheAccountExists() {
        XCTAssertTrue(AuthStore.isExistingAccount(identities: 0))
        XCTAssertFalse(AuthStore.isExistingAccount(identities: 1))
        XCTAssertFalse(AuthStore.isExistingAccount(identities: nil))
    }

    func testNewPasswordWantsEightCharactersTypedTwice() {
        XCTAssertNotNil(AuthStore.newPasswordProblem("short", again: "short"))
        XCTAssertNotNil(AuthStore.newPasswordProblem("long enough", again: "long enougH"))
        XCTAssertNil(AuthStore.newPasswordProblem("long enough", again: "long enough"))
    }

    func testResetCodeIsCheckedAsRecovery() {
        XCTAssertEqual(AuthStore.CodePurpose.resetPassword.otpType, .recovery)
        XCTAssertEqual(AuthStore.CodePurpose.signIn.otpType, .email)
        XCTAssertEqual(AuthStore.CodePurpose.confirmSignUp.otpType, .signup)
    }

    // MARK: - Sign in with Apple nonces

    /// A stand-in for Apple's identity token: only the payload matters here.
    private func fakeIdToken(nonce: String) -> String {
        let payload = try! JSONSerialization.data(withJSONObject: ["iss": "https://appleid.apple.com", "nonce": nonce])
        let body = payload.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "eyJhbGciOiJSUzI1NiJ9.\(body).signature"
    }

    func testReadsTheNonceClaimFromAToken() {
        XCTAssertEqual(AppleSignIn.nonceClaim(in: fakeIdToken(nonce: "abc123")), "abc123")
        XCTAssertNil(AppleSignIn.nonceClaim(in: "not-a-token"))
    }

    /// Two taps before the first answer: each answer still finds its own nonce.
    @MainActor
    func testEachAppleAnswerFindsItsOwnNonce() {
        let book = AppleNonceBook()
        let firstHash = book.issue()
        let secondHash = book.issue()

        let first = book.take(for: fakeIdToken(nonce: firstHash))
        XCTAssertNotNil(first)
        XCTAssertEqual(first.map(AppleSignIn.sha256), firstHash)

        let second = book.take(for: fakeIdToken(nonce: secondHash))
        XCTAssertEqual(second.map(AppleSignIn.sha256), secondHash)

        // Used once, then gone; a token we never asked for finds nothing.
        XCTAssertNil(book.take(for: fakeIdToken(nonce: firstHash)))
        XCTAssertNil(book.take(for: fakeIdToken(nonce: "never-issued")))
    }
}