import SwiftUI

/// Tells someone without a profile photo, gently, that their profile is
/// incomplete. Shown on Today by `InboxView` while `ProfilePrompt` allows it.
struct ProfilePromptCard: View {
    var onAdd: () -> Void
    var onNotNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your profile is incomplete.")
                .font(.brutTitle(20))
                .foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            Text("Add a photo so your chart feels like yours.")
                .font(.brutBody(14))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 4) {
                SancharaPrimaryButton(title: L10n.string("Add photo"), action: onAdd)
                SancharaPrimaryButton(title: L10n.string("Not now"), kind: .quiet, action: onNotNow)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutCard()
        .accessibilityElement(children: .contain)
    }
}
