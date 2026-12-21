import SwiftUI

/// The round photo (or initials) at the top right of every tab, which opens
/// You. The tab bar keeps four places; You is always one tap away here.
struct ProfileAvatarButton: View {
    var size: CGFloat = 40

    @Environment(\.navigator) private var navigator
    @Environment(\.accountDetails) private var details

    var body: some View {
        Button { navigator.open(.you) } label: {
            AvatarBadge(details: details, size: size)
                .overlay(alignment: .topTrailing) {
                    if !ProfileCompleteness(details: details).isComplete {
                        // A dot, ringed in the page colour so it reads on a photo.
                        Circle()
                            .fill(Theme.ember)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 2))
                            .offset(x: 2, y: -2)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(DipButtonStyle())
        .accessibilityLabel("You")
        .accessibilityValue(ProfileCompleteness(details: details).isComplete ? "" : L10n.string("Profile incomplete"))
        .accessibilityHint("Birth details, photo, and your account")
    }
}

private struct AccountDetailsKey: EnvironmentKey {
    static let defaultValue: BirthProfileDetails? = nil
}

extension EnvironmentValues {
    /// The signed-in person's details, for the avatar. Set by `MainTabView`.
    var accountDetails: BirthProfileDetails? {
        get { self[AccountDetailsKey.self] }
        set { self[AccountDetailsKey.self] = newValue }
    }
}
