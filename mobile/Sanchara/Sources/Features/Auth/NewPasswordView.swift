import SwiftUI

/// Choosing a new password: straight after a reset code, or from Profile.
/// The person is signed in either way, so this only updates the password.
struct NewPasswordView: View {
    /// After a reset code, "Not now" goes into the app with the old password kept.
    let canSkip: Bool
    var onDone: () -> Void = {}

    @Environment(AuthStore.self) private var auth
    @State private var password = ""
    @State private var again = ""
    @State private var saved = false
    @FocusState private var focus: Field?

    private enum Field { case password, again }

    var body: some View {
        ZStack {
            Atmosphere(mood: .dusk)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(canSkip ? L10n.string("Reset password") : L10n.string("Account")).eyebrow()
                        .padding(.top, 48)
                    Text(saved ? L10n.string("Password saved") : L10n.string("Choose a new password"))
                        .brutHeading(40)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                    Text(saved ? L10n.string("Use it next time you sign in.") : L10n.string("At least \(AuthStore.newPasswordLength) characters."))
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 10)

                    if saved {
                        SancharaPrimaryButton(title: L10n.string("Continue")) { done() }
                            .padding(.top, 32)
                    } else {
                        VStack(alignment: .leading, spacing: 20) {
                            SancharaSecureField(
                                placeholder: L10n.string("New password"),
                                text: $password,
                                textContentType: .newPassword,
                                label: L10n.string("New password")
                            )
                            .focused($focus, equals: .password)
                            .submitLabel(.next)
                            .onSubmit { focus = .again }

                            SancharaSecureField(
                                placeholder: L10n.string("Type it again"),
                                text: $again,
                                textContentType: .newPassword,
                                label: L10n.string("Type it again")
                            )
                            .focused($focus, equals: .again)
                            .submitLabel(.done)
                            .onSubmit(save)
                        }
                        .padding(.top, 32)

                        if let message = auth.errorMessage {
                            BrutNotice(text: message)
                                .padding(.top, 16)
                        }

                        SancharaPrimaryButton(title: L10n.string("Save password"), isLoading: auth.isWorking, action: save)
                            .padding(.top, 24)

                        Button(canSkip ? L10n.string("Not now") : L10n.string("Cancel")) { done() }
                            .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
                            .frame(minHeight: 44)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            auth.clearMessages()
            focus = .password
        }
    }

    private func save() {
        focus = nil
        Task {
            if await auth.setNewPassword(password, again: again) {
                password = ""
                again = ""
                saved = true
            }
        }
    }

    private func done() {
        auth.clearMessages()
        auth.mustChooseNewPassword = false
        onDone()
    }
}
