import AuthenticationServices
import CryptoKit
import Foundation
import SwiftUI

/// Sign in with Apple — the fastest way onto Astrya: no password to choose, no
/// confirmation email to wait for.
///
/// Supabase verifies Apple's identity token directly (`signInWithIdToken`), so
/// the flow is fully native: no web sheet, no redirect.
enum AppleSignIn {
    /// Apple signs the nonce we send; Supabase compares it against the raw
    /// value we pass back. That pairing is what stops a stolen token being
    /// replayed against our project.
    static func randomNonce(length: Int = 32) -> String {
        let characters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var nonce = ""
        var remaining = length
        while remaining > 0 {
            var byte: UInt8 = 0
            let status = SecRandomCopyBytes(kSecRandomDefault, 1, &byte)
            guard status == errSecSuccess else { continue }
            // Reject values that would bias the modulo, so every character is
            // equally likely.
            if byte < 252 {
                nonce.append(characters[Int(byte) % characters.count])
                remaining -= 1
            }
        }
        return nonce
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The `nonce` claim inside Apple's identity token: the hash we sent with
    /// the request. Nil when the token is not a readable JWT.
    static func nonceClaim(in idToken: String) -> String? {
        let parts = idToken.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard
            let data = Data(base64Encoded: base64),
            let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return payload["nonce"] as? String
    }

    // Apple hands over the person's name only on the very first authorization.
    // Keeping it means intake opens with the name already filled in.
    //
    // These keys keep the pre-rename prefix on purpose. The bundle id did not
    // change, so existing installs upgrade in place and carry the old keys —
    // renaming them would drop the stored name, and Apple only ever supplies
    // it once, so it could not be recovered.
    private static let firstNameKey = "astra.apple.firstName"
    private static let lastNameKey = "astra.apple.lastName"

    static func remember(_ name: PersonNameComponents) {
        let defaults = UserDefaults.standard
        if let given = name.givenName, !given.isEmpty { defaults.set(given, forKey: firstNameKey) }
        if let family = name.familyName, !family.isEmpty { defaults.set(family, forKey: lastNameKey) }
    }

    static var rememberedName: (first: String, last: String)? {
        let defaults = UserDefaults.standard
        let first = defaults.string(forKey: firstNameKey) ?? ""
        let last = defaults.string(forKey: lastNameKey) ?? ""
        return first.isEmpty && last.isEmpty ? nil : (first, last)
    }

    static func forgetName() {
        UserDefaults.standard.removeObject(forKey: firstNameKey)
        UserDefaults.standard.removeObject(forKey: lastNameKey)
    }
}

/// Every nonce handed to Apple, keyed by the hash Apple signs into its token.
///
/// A single "latest nonce" slot breaks when the button is tapped twice: the
/// second tap overwrites the value the first sign-in needs, and Supabase
/// rejects it ("Nonces mismatch"). The token names its own hash, so the
/// answer is paired with its request whatever order things happen in.
@MainActor
final class AppleNonceBook {
    static let shared = AppleNonceBook()

    private var issued: [String: String] = [:]

    /// Makes a fresh nonce and returns the hash to put on the Apple request.
    func issue() -> String {
        let raw = AppleSignIn.randomNonce()
        let hash = AppleSignIn.sha256(raw)
        issued[hash] = raw
        return hash
    }

    /// The raw nonce that belongs to this identity token. Each is used once.
    func take(for idToken: String) -> String? {
        guard let hash = AppleSignIn.nonceClaim(in: idToken) else { return nil }
        return issued.removeValue(forKey: hash)
    }
}

/// Apple's own button — its look and label are prescribed by Apple's guidelines,
/// so this wraps rather than restyles it.
struct AppleSignInButton: View {
    @Environment(AuthStore.self) private var auth

    var body: some View {
        SignInWithAppleButton(.continue) { request in
            request.requestedScopes = [.fullName, .email]
            request.nonce = AppleNonceBook.shared.issue()
        } onCompletion: { result in
            Task { await auth.completeAppleSignIn(result: result) }
        }
        .signInWithAppleButtonStyle(.white)
        .frame(height: 48)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius))
    }
}
