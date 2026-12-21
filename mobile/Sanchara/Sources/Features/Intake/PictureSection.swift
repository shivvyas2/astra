import PhotosUI
import SwiftUI

/// A person's picture while it is being chosen: a photo from the library, or
/// one of the twelve portraits. Nothing else about the person lives here, so
/// the sign-up form and the full-screen step share it.
@Observable
@MainActor
final class PictureChoice {
    var avatar: ProfileAvatar?
    /// Set from the picker; loading it sets the preview and the JPEG.
    var photoItem: PhotosPickerItem? {
        didSet {
            guard photoItem != nil, photoItem != oldValue else { return }
            isLoadingPhoto = true
            Task { await loadPickedPhoto() }
        }
    }
    var photoPreview: UIImage?
    /// What is uploaded. Nil unless a new image is chosen, which is what lets
    /// an edit keep the photo already on the profile.
    var photoJPEG: Data?
    var isLoadingPhoto = false
    var existingAvatarURL: URL?
    var errorMessage: String?

    /// A photo or an avatar, new or already on the profile.
    var hasPicture: Bool { photoJPEG != nil || existingAvatarURL != nil }

    func choose(_ choice: ProfileAvatar?) {
        photoItem = nil
        isLoadingPhoto = false
        avatar = choice
        photoPreview = choice?.image
        photoJPEG = photoPreview?.avatarJPEG()
        errorMessage = nil
    }

    private func loadPickedPhoto() async {
        guard let photoItem else { return }
        isLoadingPhoto = true

        let loaded = try? await photoItem.loadTransferable(type: Data.self)
        // An avatar chosen, or the choice undone, while this was loading
        // has already ended the wait: the late answer is not wanted.
        guard self.photoItem == photoItem else { return }
        defer { isLoadingPhoto = false }

        guard
            let data = loaded,
            let image = UIImage(data: data),
            let jpeg = image.avatarJPEG()
        else {
            errorMessage = L10n.string("That image could not be read. Try another.")
            return
        }
        avatar = nil
        errorMessage = nil
        photoPreview = UIImage(data: jpeg) ?? image
        photoJPEG = jpeg
    }
}

/// The picture part of sign-up: the person's own photo, and under it the
/// twelve portraits, as one section. Used by the sign-up form and by the
/// full-screen "Choose your picture" step.
struct PictureSection: View {
    @Bindable var picture: PictureChoice
    /// Nil when the screen around it has already said what this is for.
    var title: String?
    var isSaving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title {
                Text(title).font(.brutTitle(17))
            }
            SancharaPhotoField(selection: $picture.photoItem, preview: picture.photoPreview,
                               previewIsAvatar: picture.avatar != nil,
                               existingURL: picture.existingAvatarURL, isLoading: picture.isLoadingPhoto)
            AvatarChoices(selected: picture.avatar) { picture.choose($0) }
            if picture.photoJPEG != nil {
                Button("Undo selection") { picture.choose(nil) }
                    .font(.brutBody(14)).foregroundStyle(Theme.accent)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
        // Only a save in progress holds the choices still. A photo that is
        // slow to arrive must never lock the avatars: that would trap a
        // person on the full-screen step.
        .disabled(isSaving)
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
///
/// Save sends the details already on file, unchanged, with the picture, the
/// same request the profile editor's photo control sends
/// (`BirthProfileInput(keeping:photoJPEG:)`), read from the profile at the
/// moment it is tapped.
struct ChoosePictureView: View {
    let profile: ProfileStore
    /// Called when the server refuses the save: the account is remembered on
    /// the device and not asked again.
    var onRefused: () -> Void = {}
    /// Called once the step is over for this launch: saved, or put off.
    var finish: () -> Void
    /// Opened from You to change the picture: Cancel instead of Sign out.
    var isChange = false

    @Environment(AuthStore.self) private var auth
    @State private var picture: PictureChoice
    @State private var isSaving = false
    @State private var failure: String?

    /// `choice` and `failure` start the step part-way, for pictures of it.
    init(profile: ProfileStore, choice: ProfileAvatar? = nil, failure: String? = nil, isChange: Bool = false,
         onRefused: @escaping () -> Void = {}, finish: @escaping () -> Void) {
        self.profile = profile
        self.isChange = isChange
        self.onRefused = onRefused
        self.finish = finish
        let picture = PictureChoice()
        if let choice { picture.choose(choice) }
        _picture = State(initialValue: picture)
        _failure = State(initialValue: failure)
    }

    /// One line: why saving failed, or why the photo could not be read.
    private var problem: String? { failure ?? picture.errorMessage }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Choose your picture")
                            .font(.system(.largeTitle, design: .serif))
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Pick a photo or an avatar for your profile.")
                            .font(.brutBody(15))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    PictureSection(picture: picture, title: nil, isSaving: isSaving)

                    if let problem {
                        BrutNotice(text: problem)
                    }

                    VStack(spacing: 8) {
                        SancharaPrimaryButton(title: L10n.string("Save"), isLoading: isSaving) { save() }
                            .disabled(!canSave)
                            .opacity(canSave ? 1 : 0.4)

                        // Offered after any failed save, or when the photo could
                        // not be read, so no state leaves a person with nothing
                        // to press.
                        if problem != nil && !isChange {
                            Button("Continue for now", action: finish)
                                .buttonStyle(BrutButtonStyle(kind: .quiet))
                                .frame(minHeight: 44)
                        }

                        if isChange {
                            Button("Cancel", action: finish)
                                .buttonStyle(BrutButtonStyle(kind: .quiet))
                                .frame(minHeight: 44)
                                .disabled(isSaving)
                        } else {
                            // The same control, in the same place, as the sign-up
                            // form: someone on the wrong account can leave.
                            // Not while a save is on its way: it would land on an
                            // account that is no longer signed in here.
                            Button("Sign out") { Task { await auth.signOut() } }
                                .buttonStyle(BrutButtonStyle(kind: .quiet))
                                .frame(minHeight: 44)
                                .disabled(isSaving)
                                .opacity(isSaving ? 0.4 : 1)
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

    private var canSave: Bool { picture.photoJPEG != nil && !picture.isLoadingPhoto && !isSaving }

    private func save() {
        // One save at a time: the flag is set before the task starts, so a
        // second tap finds it set.
        guard canSave, let jpeg = picture.photoJPEG else { return }
        isSaving = true
        failure = nil
        Task {
            defer { isSaving = false }
            guard let details = profile.details, profile.timeFlag == .merged else {
                failure = PicturePrompt.failureMessage(URLError(.cannotConnectToHost))
                return
            }
            do {
                try await SancharaAPI.saveProfile(BirthProfileInput(keeping: details, photoJPEG: jpeg))
            } catch {
                if PicturePrompt.isRefusal(error) { onRefused() }
                failure = PicturePrompt.failureMessage(error)
                return
            }
            // The save worked. The button stays busy while the profile reloads,
            // so the app opens on the new picture, not on "incomplete". A reload
            // that fails or is slow still ends the step: it is finished either
            // way, and the reload carries on by itself.
            let completed = await PicturePrompt.waitUpTo(PicturePrompt.chartWait) { await profile.load() }
            // The server said ok. If the reload completed and there is still
            // no picture, the upload did not land: say so, and do not go in
            // as if it had worked.
            if PicturePrompt.outcome(reloadCompleted: completed, details: profile.details) == .notStored {
                failure = PicturePrompt.failureMessage(URLError(.cannotConnectToHost))
                return
            }
            finish()
        }
    }
}
