import SwiftUI

/// The picture part of sign-up: the person's own photo, and under it the
/// twelve portraits, as one section. Used by the sign-up form and by the
/// full-screen "Choose your picture" step.
struct PictureSection: View {
    @Bindable var form: IntakeStore
    /// Nil when the screen around it has already said what this is for.
    var title: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title {
                Text(title).font(.brutTitle(17))
            }
            SancharaPhotoField(selection: $form.photoItem, preview: form.photoPreview,
                               existingURL: form.existingAvatarURL, isLoading: form.isLoadingPhoto)
            AvatarChoices(selected: form.avatar) { form.choose($0) }
            if form.photoJPEG != nil {
                Button("Undo selection") { form.choose(nil) }
                    .font(.brutBody(14)).foregroundStyle(Theme.accent)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
        // Only a save in progress holds the choices still. A photo that is
        // slow to arrive must never lock the avatars: that would trap a
        // person on the full-screen step.
        .disabled(form.isSaving)
    }
}

/// The twelve portraits in even rows: six across where they fit (two rows),
/// four across where they do not (three rows), never smaller, never clipped.
/// Six need 308 points, which a 320 point phone (272 inside the margins) lacks.
/// Each is 48 points square for the touch, a 42 point circle inside it, and
/// the selected one wears a 2 point ring in the space between.
struct AvatarChoices: View {
    let selected: ProfileAvatar?
    let choose: (ProfileAvatar) -> Void

    private static let cell: CGFloat = 48
    private static let gap: CGFloat = 8

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rows(of: 6, rowGap: Self.gap)
            // Four across leaves about 27 points between circles on the
            // narrowest phone, so the rows sit that far apart too.
            rows(of: 4, rowGap: 24)
        }
    }

    /// Rows are justified: the first and last circle of every row sit on the
    /// section's edges, and the space between spreads evenly.
    private func rows(of count: Int, rowGap: CGFloat) -> some View {
        let all = ProfileAvatar.allCases
        let chunks = stride(from: 0, to: all.count, by: count).map { Array(all[$0..<min($0 + count, all.count)]) }
        return VStack(spacing: rowGap) {
            ForEach(chunks.indices, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(chunks[row].indices, id: \.self) { column in
                        if column > 0 { Spacer(minLength: Self.gap - 4) }
                        button(chunks[row][column])
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func button(_ avatar: ProfileAvatar) -> some View {
        let isSelected = selected == avatar
        return Button { choose(avatar) } label: {
            Image(uiImage: avatar.image)
                .resizable()
                .scaledToFill()
                .frame(width: Self.cell - 6, height: Self.cell - 6)
                .clipShape(Circle())
                .frame(width: Self.cell, height: Self.cell)
                .overlay(Circle().strokeBorder(isSelected ? Theme.accent : Theme.line, lineWidth: isSelected ? 2 : 1))
                .contentShape(Circle())
        }
        .buttonStyle(DipButtonStyle())
        .accessibilityLabel(Text(verbatim: avatar.label + ", " + L10n.string("avatar")))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Shown once, full screen, to an account that has no picture. One button
/// saves; if that fails, "Continue for now" is offered and the step comes
/// back the next time the app opens.
struct ChoosePictureView: View {
    let details: BirthProfileDetails
    /// Called once the step is over for this launch: saved, or put off.
    var finish: () -> Void

    @State private var form: IntakeStore
    @State private var saveFailed = false

    init(details: BirthProfileDetails, finish: @escaping () -> Void) {
        self.details = details
        self.finish = finish
        _form = State(initialValue: PicturePrompt.form(for: details))
    }

    /// Why saving cannot go on, in one line: a failed save, or a photo that
    /// could not be read.
    private var problem: String? {
        saveFailed ? L10n.string("Could not save your picture. Check your connection and try again.") : form.errorMessage
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Choose your picture")
                        .font(.system(.largeTitle, design: .serif))
                        .fixedSize(horizontal: false, vertical: true)

                    PictureSection(form: form, title: nil)

                    if let problem {
                        BrutNotice(text: problem)
                    }

                    VStack(spacing: 8) {
                        SancharaPrimaryButton(title: L10n.string("Save"), isLoading: form.isSaving) {
                            saveFailed = false
                            Task {
                                if await form.save() { finish() } else { saveFailed = true }
                            }
                        }
                        .disabled(!form.hasPicture || !form.canSave || form.isSaving)
                        .opacity(form.hasPicture && form.canSave ? 1 : 0.4)

                        // Offered once something has gone wrong, or when the saved
                        // details can never be saved, so no state leaves a person
                        // with nothing to press.
                        if problem != nil || !form.isComplete {
                            Button("Continue for now", action: finish)
                                .buttonStyle(BrutButtonStyle(kind: .quiet))
                                .frame(minHeight: 44)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
            }
        }
    }
}
