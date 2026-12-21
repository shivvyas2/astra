import PhotosUI
import SwiftUI

/// The "Add photo" control from `components/IntakeForm.tsx`: a round photo
/// with a small lime "+" badge, and a label beneath saying what a tap does.
///
/// Uses `PhotosPicker`, which runs out of process, so the app never asks for
/// photo library permission — the person picks one image and only that image
/// is handed over.
struct SancharaPhotoField: View {
    @Binding var selection: PhotosPickerItem?
    /// The newly picked image, if any.
    let preview: UIImage?
    /// The preview is a chosen portrait, not the person's own photo.
    var previewIsAvatar = false
    /// The photo already on the profile, shown until a new one is picked.
    let existingURL: URL?
    var isLoading: Bool = false

    private var hasPhoto: Bool { Self.hasPhoto(preview: preview, previewIsAvatar: previewIsAvatar, existingURL: existingURL) }

    /// A portrait is not a photo: the caption says "Change photo" only for
    /// the person's own photo, new or already stored.
    static func hasPhoto(preview: UIImage?, previewIsAvatar: Bool, existingURL: URL?) -> Bool {
        (preview != nil && !previewIsAvatar) || existingURL != nil
    }

    var body: some View {
        PhotosPicker(selection: $selection, matching: .images, photoLibrary: .shared()) {
            VStack(alignment: .leading, spacing: 10) {
                AvatarCircle(image: preview, url: existingURL, isLoading: isLoading)
                Text(hasPhoto ? L10n.string("Change photo") : L10n.string("Add a photo")).eyebrow()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle())
        .accessibilityLabel(hasPhoto ? L10n.string("Change profile photo") : L10n.string("Add a profile photo"))
    }
}

/// A round photo with a one-point ring and, at its lower right, the small
/// lime "+" that says it can be changed. Shared by intake and the profile.
struct AvatarCircle: View {
    let image: UIImage?
    let url: URL?
    var isLoading: Bool = false
    var size: CGFloat = 84
    var showsBadge: Bool = true

    var body: some View {
        ZStack {
            Circle().fill(Theme.fg.opacity(0.06))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let url {
                AsyncImage(url: url) { loaded in
                    loaded.resizable().scaledToFill()
                } placeholder: {
                    ProgressView().tint(Theme.muted)
                }
            } else {
                Image(systemName: "person")
                    .font(.scaled(size: size * 0.34, weight: .light))
                    .foregroundStyle(Theme.muted)
            }
            if isLoading {
                Theme.bg.opacity(0.55)
                ProgressView().tint(Theme.fg)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.line, lineWidth: Theme.lineWidth))
        .overlay(alignment: .bottomTrailing) {
            if showsBadge && !isLoading {
                Image(systemName: "plus")
                    .font(.scaled(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Theme.accent))
                    .overlay(Circle().stroke(Theme.bg, lineWidth: 2))
                    .offset(x: 2, y: 2)
            }
        }
        .accessibilityHidden(true)
    }
}

extension UIImage {
    /// Downscales and compresses for upload.
    ///
    /// A modern phone photo is several megabytes and gets shown at 72 points;
    /// sending the original would make intake feel broken on a slow connection
    /// for no visible gain.
    func avatarJPEG(maxDimension: CGFloat = 1024, quality: CGFloat = 0.8) -> Data? {
        let longest = max(size.width, size.height)
        guard longest > 0 else { return nil }

        let scale = min(1, maxDimension / longest)
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}

/// The twelve portraits offered at sign-up: six men and six women, each with
/// something from the sky behind them. The art is in the asset catalog as
/// `Avatar-<Name>` (512 by 512, square: the app clips it to a circle), and the
/// editable sources are in `docs/design/avatars`. Choosing one sends it up as
/// the profile photo, exactly as a photo from the library is sent.
enum ProfileAvatar: CaseIterable {
    case orbit, crescent, kundli, rings, wheel, saturn, sun, phases, comet, constellation, eclipse, horizon

    var assetName: String {
        let name = String(describing: self)
        return "Avatar-" + name.prefix(1).uppercased() + name.dropFirst()
    }

    /// What VoiceOver reads, with "avatar" after it.
    var label: String {
        switch self {
        case .orbit: L10n.string("Orbit")
        case .crescent: L10n.string("Crescent")
        case .kundli: L10n.string("Kundli")
        case .rings: L10n.string("Rings")
        case .wheel: L10n.string("Wheel")
        case .saturn: L10n.string("Saturn")
        case .sun: L10n.string("Sun")
        case .phases: L10n.string("Phases")
        case .comet: L10n.string("Comet")
        case .constellation: L10n.string("Constellation")
        case .eclipse: L10n.string("Eclipse")
        case .horizon: L10n.string("Horizon")
        }
    }

    var image: UIImage { UIImage(named: assetName) ?? UIImage() }
}
