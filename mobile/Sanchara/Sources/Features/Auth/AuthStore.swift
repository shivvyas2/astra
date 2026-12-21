import AuthenticationServices
import Foundation
import Supabase

/// Auth state for the app.
///
/// Sign-in and sign-up are separate, deliberate paths — a person who mistypes a
/// password should be told that, not silently pushed into creating a second
/// account. The screen picks which one to open with; the store never guesses.
@Observable
@MainActor
final class AuthStore {
    enum State {
        case loading
        case signedOut
        case signedIn
        /// A six-digit code has been emailed or texted and is waiting to be entered.
        case awaitingCode(CodeDestination)
    }

    /// Where the waiting code went.
    enum CodeDestination: Equatable, Codable {
        case email(String, CodePurpose)
        /// E.164, as sent to Supabase.
        case phone(String)
    }

    /// Which code was sent, which decides how it is verified.
    enum CodePurpose: Equatable, Codable {
        /// Passwordless sign-in or sign-up.
        case signIn
        /// Confirming the address on an account created with a password.
        case confirmSignUp
        /// Forgot password: proves the address, then a new password is chosen.
        case resetPassword

        var otpType: EmailOTPType {
            switch self {
            case .signIn: .email
            case .confirmSignUp: .signup
            case .resetPassword: .recovery
            }
        }
    }

    /// Supabase's default minimum. Stated up front rather than after a round trip.
    nonisolated static let minimumPasswordLength = 6
    /// A new password after a reset, or from Profile: the website asks for 8 too.
    nonisolated static let newPasswordLength = 8
    /// Supabase emails a six-digit code.
    nonisolated static let codeLength = 6

    var state: State = .loading
    var errorMessage: String?
    var notice: String?
    /// The code being waited for, for the code screen's timers.
    var pendingCode: PendingCode? {
        didSet { PendingCode.save(pendingCode) }
    }
    var isWorking = false
    /// Set when sign-up finds an existing account, so the screen can switch to
    /// sign-in with the email already filled in.
    var shouldSwitchToSignIn = false
    /// A reset code has signed them in; the next screen asks for the new password.
    var mustChooseNewPassword = false
    /// Said once on the first signed-in screen, after sign-up found an
    /// existing account and signed them in to it.
    var welcomeBack: String?

    func start() async {
        state = (try? await Supa.client.auth.session) != nil ? .signedIn : .signedOut
        // A session restored from the keychain (a reinstall wipes the
        // defaults but not the keychain) means this person has an account.
        if case .signedIn = state { Self.rememberSignedInBefore() }
        if case .signedOut = state, let held = PendingCode.restore() {
            pendingCode = held
            state = .awaitingCode(held.destination)
        } else {
            pendingCode = nil
        }
        for await change in Supa.client.auth.authStateChanges {
            switch change.event {
            case .signedIn, .tokenRefreshed:
                if change.session != nil {
                    pendingCode = nil
                    Self.rememberSignedInBefore()
                    state = .signedIn
                }
            case .signedOut:
                state = .signedOut
            default:
                break
            }
        }
    }

    // MARK: - Waiting for a code

    private func awaitCode(_ destination: CodeDestination, sent: Bool) {
        var pending = PendingCode(destination: destination)
        if sent { pending.sent(at: .now, again: false) }
        pendingCode = pending
        state = .awaitingCode(destination)
    }

    /// Asked for again in a hurry: the first code is on its way, so wait there.
    private func isAlreadyWaiting(for destination: CodeDestination) -> Bool {
        guard let pendingCode, pendingCode.destination == destination, pendingCode.resendIn(at: .now) > 0 else { return false }
        state = .awaitingCode(destination)
        return true
    }

    /// Back to the sign-in form, with nothing pending.
    func leaveCodeScreen() {
        pendingCode = nil
        clearMessages()
        state = .signedOut
    }

    /// Supabase's words for a code that did not go, or could not be checked.
    nonisolated static func codeProblem(_ error: Error) -> String {
        if error is URLError { return L10n.string("No connection. Check it and try again.") }
        let message = error.localizedDescription.lowercased()
        if message.contains("email rate limit") || message.contains("sms rate limit") {
            return L10n.string("We can't send more codes just now. Try again in a while, or use another way to sign in.")
        }
        if message.contains("security purposes") || message.contains("rate") || message.contains("too many") {
            return L10n.string("Too many tries. Wait a minute and try again.")
        }
        if message.contains("error sending") { return L10n.string("The code could not be sent. Try again in a moment.") }
        return error.localizedDescription
    }

    /// Whether the answer was "wrong code" rather than "could not check it".
    nonisolated static func isWrongCode(_ error: Error) -> Bool {
        guard !(error is URLError) else { return false }
        let message = error.localizedDescription.lowercased()
        return message.contains("expired") || message.contains("invalid") || message.contains("token")
    }

    // MARK: - Validation

    /// Pure and actor-free, so validation can be checked without the store.
    nonisolated static func emailLooksValid(_ email: String) -> Bool {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let at = trimmed.firstIndex(of: "@"), at != trimmed.startIndex else { return false }
        let domain = trimmed[trimmed.index(after: at)...]
        return domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".")
            && !trimmed.contains(" ")
    }

    private func validate(email: String, password: String) -> String? {
        if !Self.emailLooksValid(email) { return L10n.string("That email doesn't look right.") }
        if password.count < Self.minimumPasswordLength {
            return L10n.string("Passwords need at least \(Self.minimumPasswordLength) characters.")
        }
        return nil
    }

    // MARK: - Sign in

    func signIn(email rawEmail: String, password: String) async {
        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        clearMessages()
        if let problem = validate(email: email, password: password) {
            errorMessage = problem
            return
        }
        isWorking = true
        defer { isWorking = false }

        do {
            try await Supa.client.auth.signIn(email: email, password: password)
            Self.rememberSignedInBefore()
            state = .signedIn
        } catch {
            switch Self.signInResult(error) {
            case .unconfirmed:
                // Signed up before and never confirmed: their old code is long
                // gone, so a fresh one is sent before the code screen asks for it.
                awaitCode(.email(email, .confirmSignUp), sent: false)
                await resendCode()
            case .wrongPassword:
                errorMessage = L10n.string("Incorrect email or password. Try again, or get a code by email.")
            case .failed(let message):
                errorMessage = message
            case .signedIn, .cancelled:
                break
            }
        }
    }

    // MARK: - Sign up

    func signUp(email rawEmail: String, password: String) async {
        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        clearMessages()
        if let problem = validate(email: email, password: password) {
            errorMessage = problem
            return
        }
        isWorking = true
        defer { isWorking = false }

        let created: SignUpResult
        do {
            let response = try await Supa.client.auth.signUp(
                email: email,
                password: password,
                redirectTo: AppConfig.apiBaseURL.appendingPathComponent("auth/callback")
            )
            // Supabase answers for an address that already has an account with
            // a made-up user and sends nothing, so nobody can probe for
            // accounts. Waiting for a code here would be waiting for ever.
            if response.session == nil, Self.isExistingAccount(identities: response.user.identities?.count) {
                created = .existingAccount
            } else {
                created = response.session != nil ? .created : .createdAwaitingCode
            }
        } catch {
            let message = error.localizedDescription.lowercased()
            created = message.contains("already registered") || message.contains("already exists")
                || message.contains("already been registered")
                ? .existingAccount : .failed(error.localizedDescription)
        }

        // The account is already there: one attempt to sign in with the same
        // details. The password goes no further than these two calls.
        var retried: SignInResult?
        if created == .existingAccount {
            do {
                try await Supa.client.auth.signIn(email: email, password: password)
                retried = .signedIn
            } catch {
                retried = Self.signInResult(error)
            }
        }

        switch Self.afterSignUp(created, signIn: retried) {
        case .signedIn:
            Self.rememberSignedInBefore()
            state = .signedIn
        case .confirmEmail:
            Self.rememberSignedInBefore()
            awaitCode(.email(email, .confirmSignUp), sent: true)
        case .signedInExisting:
            Self.rememberSignedInBefore()
            welcomeBack = L10n.string("You already have an account, so we signed you in.")
            state = .signedIn
        case .askForPassword:
            errorMessage = Self.existingAccountMessage
            shouldSwitchToSignIn = true
        case .confirmExisting:
            awaitCode(.email(email, .confirmSignUp), sent: false)
            await resendCode()
        case .error(let message):
            errorMessage = message
        case .stay:
            break
        }
    }

    /// The made-up user has no identities; a new one has its email identity.
    nonisolated static func isExistingAccount(identities: Int?) -> Bool { identities == 0 }

    // MARK: - An existing account that tries to sign up

    /// What creating the account came to.
    enum SignUpResult: Equatable {
        /// Created and signed in (email confirmation is off).
        case created
        /// Created; a code to confirm the address is on its way.
        case createdAwaitingCode
        /// The address already has an account.
        case existingAccount
        case failed(String)
    }

    /// What signing in with the same email and password came to.
    enum SignInResult: Equatable {
        case signedIn
        case wrongPassword
        /// The account was made earlier and its address never confirmed.
        case unconfirmed
        /// The request was called off: nothing to tell the person.
        case cancelled
        case failed(String)
    }

    /// Where the person ends up.
    enum SignUpStep: Equatable {
        case signedIn
        case confirmEmail
        /// Signed in to the account they already had, and told so.
        case signedInExisting
        /// On Sign in, email kept, asked for the password of the account.
        case askForPassword
        /// The old account's address still needs confirming: a fresh code.
        case confirmExisting
        /// Shown as it is, still on Create account.
        case error(String)
        /// Nothing to say: still on Create account, as it was.
        case stay
    }

    /// Said to someone who tried to create an account for an address that
    /// has one. True whether that account has a password or was made with
    /// Apple or a code.
    nonisolated static var existingAccountMessage: String {
        L10n.string("You already have an account with this email. Sign in with your password, or get a code by email.")
    }

    /// Someone who already has an account and tries to create one is signed
    /// in when the password matches, and asked for it when it does not.
    nonisolated static func afterSignUp(_ signUp: SignUpResult, signIn: SignInResult?) -> SignUpStep {
        switch signUp {
        case .created: return .signedIn
        case .createdAwaitingCode: return .confirmEmail
        case .failed(let message): return .error(message)
        case .existingAccount:
            switch signIn {
            case .signedIn: return .signedInExisting
            case .wrongPassword, nil: return .askForPassword
            case .unconfirmed: return .confirmExisting
            case .failed(let message): return .error(message)
            case .cancelled: return .stay
            }
        }
    }

    /// Sorts a sign-in failure by what it means for the person.
    nonisolated static func signInResult(_ error: Error) -> SignInResult {
        if error is CancellationError { return .cancelled }
        if let request = error as? URLError {
            switch request.code {
            case .cancelled:
                return .cancelled
            case .timedOut:
                return .failed(L10n.string("That took too long. Try again."))
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost,
                 .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff, .callIsActive:
                return .failed(L10n.string("No connection. Check it and try again."))
            default:
                // The system's wording ("NSURLErrorDomain error -1011")
                // means nothing to anyone signing in.
                return .failed(L10n.string("Something went wrong. Please try again."))
            }
        }
        let message = error.localizedDescription.lowercased()
        if message.contains("not confirmed") { return .unconfirmed }
        if message.contains("invalid login") || message.contains("credentials") { return .wrongPassword }
        return .failed(error.localizedDescription)
    }

    // MARK: - Sign in with Apple

    /// Completes the native Apple flow by handing Apple's identity token to
    /// Supabase. No password, no confirmation email — the account exists the
    /// moment Apple vouches for it.
    func completeAppleSignIn(result: Result<ASAuthorization, Error>, nonces: AppleNonceBook = .shared) async {
        clearMessages()
        switch result {
        case .failure(let error):
            // Dismissing the sheet is a normal action, not an error to report.
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            errorMessage = L10n.string("Apple sign-in didn't complete. Try again.")

        case .success(let authorization):
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let tokenData = credential.identityToken,
                let idToken = String(data: tokenData, encoding: .utf8)
            else {
                errorMessage = L10n.string("Apple didn't return a sign-in token.")
                return
            }
            // The token carries the hash of the nonce its own request sent.
            guard let rawNonce = nonces.take(for: idToken) else {
                errorMessage = L10n.string("Apple sign-in didn't complete. Try again.")
                return
            }

            isWorking = true
            defer { isWorking = false }
            do {
                try await Supa.client.auth.signInWithIdToken(
                    credentials: .init(provider: .apple, idToken: idToken, nonce: rawNonce)
                )
                // Apple sends the name only on the first authorization ever, so
                // it is kept for intake rather than dropped.
                if let name = credential.fullName { AppleSignIn.remember(name) }
                Self.rememberSignedInBefore()
                state = .signedIn
            } catch {
                // Supabase's own wording ("invalid nonce…") means nothing to
                // a person and is English only; a network error stays as is.
                errorMessage = "\(error)".localizedCaseInsensitiveContains("nonce")
                    ? L10n.string("Apple sign-in didn't complete. Try again.")
                    : error.localizedDescription
            }
        }
    }

    // MARK: - Email codes

    /// The easiest way in: no password to choose. Supabase sends a six-digit
    /// code, which beats a link on a phone — the code can be typed into the app
    /// that is already open, with no hop out to a mail client and back.
    func sendEmailCode(email rawEmail: String) async {
        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        clearMessages()
        guard Self.emailLooksValid(email) else {
            errorMessage = L10n.string("Enter your email first.")
            return
        }
        guard !isAlreadyWaiting(for: .email(email, .signIn)) else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            // `redirectTo` gives a link in an older email template somewhere to land.
            try await Supa.client.auth.signInWithOTP(
                email: email,
                redirectTo: AppConfig.apiBaseURL.appendingPathComponent("auth/callback")
            )
            awaitCode(.email(email, .signIn), sent: true)
        } catch {
            errorMessage = Self.codeProblem(error)
        }
    }

    // MARK: - Forgot password

    /// Emails a six-digit reset code. Whether an account exists is never said:
    /// the code screen follows either way.
    func sendResetCode(email rawEmail: String) async {
        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        clearMessages()
        guard Self.emailLooksValid(email) else {
            errorMessage = L10n.string("Enter your email first.")
            return
        }
        guard !isAlreadyWaiting(for: .email(email, .resetPassword)) else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await Supa.client.auth.resetPasswordForEmail(email)
            awaitCode(.email(email, .resetPassword), sent: true)
        } catch {
            errorMessage = Self.codeProblem(error)
        }
    }

    /// Why a new password will not do, or nil when it will.
    nonisolated static func newPasswordProblem(_ password: String, again: String) -> String? {
        if password.count < newPasswordLength { return L10n.string("Use at least \(newPasswordLength) characters.") }
        if password != again { return L10n.string("The two passwords don't match.") }
        return nil
    }

    /// Saves a new password for the signed-in account. True when it was saved.
    func setNewPassword(_ password: String, again: String) async -> Bool {
        clearMessages()
        if let problem = Self.newPasswordProblem(password, again: again) {
            errorMessage = problem
            return false
        }
        isWorking = true
        defer { isWorking = false }
        do {
            try await Supa.client.auth.update(user: UserAttributes(password: password))
            mustChooseNewPassword = false
            return true
        } catch {
            let message = error.localizedDescription.lowercased()
            if message.contains("different from the old") {
                errorMessage = L10n.string("That's your current password. Choose a different one.")
            } else if message.contains("weak") || message.contains("pwned") || message.contains("known") {
                errorMessage = L10n.string("That password is too easy to guess. Try a longer one.")
            } else {
                errorMessage = Self.codeProblem(error)
            }
            return false
        }
    }

    // MARK: - Phone codes

    /// Sign-in and sign-up are one path by phone: Supabase creates the account
    /// on the first code, and there is no password to get wrong.
    func sendPhoneCode(country: PhoneCountry, number: String) async {
        clearMessages()
        guard let phone = country.e164(number) else {
            errorMessage = number.isEmpty
                ? L10n.string("Enter your phone number first.")
                : L10n.string("That doesn't look like a \(country.name) mobile number.")
            return
        }
        guard !isAlreadyWaiting(for: .phone(phone)) else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await Supa.client.auth.signInWithOTP(phone: phone)
            awaitCode(.phone(phone), sent: true)
        } catch {
            errorMessage = Self.phoneError(error)
        }
    }

    /// Supabase's wording when the phone provider is off or Twilio refuses.
    private static func phoneError(_ error: Error) -> String {
        let message = error.localizedDescription.lowercased()
        if message.contains("provider") || message.contains("unsupported") || message.contains("disabled") {
            return L10n.string("Phone sign-in isn't available right now. Use email or Apple instead.")
        }
        if message.contains("rate") || message.contains("too many") {
            return L10n.string("Too many codes for this number. Wait a minute and try again.")
        }
        return error.localizedDescription
    }

    /// Digits only: people paste codes with stray spaces, and an email client
    /// will sometimes wrap one in punctuation.
    nonisolated static func normalizedCode(_ input: String) -> String {
        String(input.filter(\.isNumber).prefix(codeLength))
    }

    /// True when the code should be cleared to type again; false when it could
    /// not be checked and is worth pressing Continue on.
    @discardableResult
    func verifyCode(_ input: String) async -> Bool {
        guard case .awaitingCode(let destination) = state, !isWorking else { return false }
        pendingCode?.unlockIfDue(at: .now)
        guard (pendingCode?.lockedFor(at: .now) ?? 0) == 0 else { return true }
        let code = Self.normalizedCode(input)
        clearMessages()
        guard code.count == Self.codeLength else {
            if case .phone = destination {
                errorMessage = L10n.string("Enter the \(Self.codeLength) digits from the text.")
            } else {
                errorMessage = L10n.string("Enter the \(Self.codeLength) digits from the email.")
            }
            return false
        }
        isWorking = true
        defer { isWorking = false }
        do {
            switch destination {
            case .email(let email, let purpose):
                try await Supa.client.auth.verifyOTP(email: email, token: code, type: purpose.otpType)
            case .phone(let phone):
                try await Supa.client.auth.verifyOTP(phone: phone, token: code, type: .sms)
            }
            Self.rememberSignedInBefore()
            pendingCode = nil
            if case .email(_, .resetPassword) = destination { mustChooseNewPassword = true }
            state = .signedIn
            return true
        } catch {
            guard Self.isWrongCode(error) else {
                errorMessage = Self.codeProblem(error)
                return false
            }
            pendingCode?.wrongCode(at: .now)
            errorMessage = L10n.string("That code didn't work. It may have expired, so send a new one.")
            return true
        }
    }

    /// Sends another code for whichever flow is waiting.
    func resendCode() async {
        guard case .awaitingCode(let destination) = state, !isWorking else { return }
        // The button is off until then; this holds whatever calls it.
        guard (pendingCode?.resendIn(at: .now) ?? 0) == 0 else { return }
        let again = pendingCode?.sentAt != nil
        clearMessages()
        isWorking = true
        defer { isWorking = false }
        do {
            switch destination {
            case .phone(let phone):
                try await Supa.client.auth.signInWithOTP(phone: phone)
            case .email(let email, .signIn):
                try await Supa.client.auth.signInWithOTP(
                    email: email,
                    redirectTo: AppConfig.apiBaseURL.appendingPathComponent("auth/callback")
                )
            case .email(let email, .resetPassword):
                try await Supa.client.auth.resetPasswordForEmail(email)
            case .email(let email, .confirmSignUp):
                try await Supa.client.auth.resend(
                    email: email,
                    type: .signup,
                    emailRedirectTo: AppConfig.apiBaseURL.appendingPathComponent("auth/callback")
                )
            }
            pendingCode?.sent(at: .now, again: again)
            notice = L10n.string("Sent again. It can take a minute to arrive.")
        } catch {
            if case .phone = destination { errorMessage = Self.phoneError(error) } else { errorMessage = Self.codeProblem(error) }
        }
    }

    func signOut() async {
        // Stop alerts for this device before the token is gone, so the next
        // person to sign in here does not get the previous account's readings.
        await PushStore.shared.unregister()
        try? await Supa.client.auth.signOut()
        // The chart, the birth details, and the last reading outlive the session
        // otherwise — they are on disk in the app group, and the widget would go
        // on showing them to whoever signs in next.
        ChartCache.shared.clear()
        ChartSetCache.shared.clear()
        pendingCode = nil
        mustChooseNewPassword = false
        welcomeBack = nil
        clearMessages()
        state = .signedOut
    }

    /// Handles a link from an older email. Codes are what we send now.
    func handle(url: URL) async {
        do {
            try await Supa.client.auth.session(from: url)
            Self.rememberSignedInBefore()
            state = .signedIn
        } catch {
            errorMessage = L10n.string("That link has expired. Enter your email and get a code instead.")
        }
    }

    func clearMessages() {
        errorMessage = nil
        notice = nil
        shouldSwitchToSignIn = false
    }

    // MARK: - First run

    // Pre-rename key, kept deliberately: the bundle id is unchanged, so
    // renaming it would show every returning user the first-run screen.
    private static let signedInBeforeKey = "astra.hasSignedInBefore"

    /// A device that has never had an account opens on "create account"; a
    /// returning one opens on "sign in".
    static var hasSignedInBefore: Bool {
        UserDefaults.standard.bool(forKey: signedInBeforeKey)
    }

    static func rememberSignedInBefore() {
        UserDefaults.standard.set(true, forKey: signedInBeforeKey)
    }
}
