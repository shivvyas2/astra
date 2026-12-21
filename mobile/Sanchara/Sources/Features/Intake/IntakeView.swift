import PhotosUI
import SwiftUI

/// Birth-detail intake — the native counterpart of `components/IntakeForm.tsx`,
/// posting to the same `POST /api/profile` route, which computes and stores
/// both charts with the Swiss Ephemeris.
struct IntakeView: View {
    /// Existing details, when the screen is opened to edit rather than to create.
    var initial: BirthProfileDetails?
    /// Opened from the kundli's "Add birth time": starts with the time picker
    /// showing rather than the "I don't know" panel.
    var addingBirthTime = false
    /// Present only when shown as a sheet from the profile.
    var onCancel: (() -> Void)?
    /// Called after the chart is built, so the app can move on to the reading.
    var onSaved: () async -> Void

    @Environment(AuthStore.self) private var auth
    @State private var form = IntakeStore()
    @State private var didPrefill = false

    private var isEditing: Bool { initial != nil }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Birth details").eyebrow()
                        Text(addingBirthTime ? L10n.string("Add your birth time.") : isEditing ? L10n.string("Update your details.") : L10n.string("Let's build your chart."))
                            .font(.system(.largeTitle, design: .serif))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(
                            isEditing
                                ? L10n.string("Changing your birth data recomputes your chart.")
                                : L10n.string("Your real chart comes from the date, time, and place you were born.")
                        )
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Text("Choose a photo or avatar (optional)").font(.brutTitle(17))
                        HStack(spacing: 12) {
                            SancharaPhotoField(selection: $form.photoItem, preview: form.photoPreview,
                                               existingURL: form.existingAvatarURL, isLoading: form.isLoadingPhoto)
                            Spacer(minLength: 0)
                            ForEach(SkyAvatar.allCases, id: \.self) { avatar in
                                Button { form.choose(avatar) } label: {
                                    Image(uiImage: avatar.image).resizable().scaledToFit().clipShape(Circle())
                                        .frame(width: 48, height: 48)
                                        .padding(3)
                                        .overlay(Circle().stroke(form.avatar == avatar ? Theme.accent : Theme.line,
                                                                 lineWidth: form.avatar == avatar ? 2 : 1))
                                }
                                .accessibilityLabel(avatar.label)
                                .accessibilityAddTraits(form.avatar == avatar ? .isSelected : [])
                            }
                        }
                        if form.photoJPEG != nil {
                            Button("Undo selection") { form.choose(nil) }
                                .font(.brutBody(14)).foregroundStyle(Theme.accent)
                        }
                    }
                    .disabled(form.isSaving || form.isLoadingPhoto)

                    VStack(alignment: .leading, spacing: 14) {
                        Text("Use your full name for numerology.").font(.brutBody(15)).foregroundStyle(Theme.muted)
                        nameField("First name", text: $form.firstName, type: .givenName)
                        nameField("Last name", text: $form.lastName, type: .familyName)
                        if form.namesNeedAttention {
                            Text("Check both names. Use letters, not numbers, links or placeholders.")
                                .font(.brutBody(14)).foregroundStyle(Theme.ember)
                        }
                    }

                    BirthDetailsFields(form: form)

                    if !isEditing {
                        Toggle(isOn: $form.confirmed) {
                            Text("I checked my name, birth date, time and place.").font(.brutBody(15))
                        }
                        .tint(Theme.accent)
                        .disabled(!form.isComplete)
                    }

                    if let error = form.errorMessage {
                        BrutNotice(text: error)
                    }

                    VStack(spacing: 8) {
                        SancharaPrimaryButton(
                            title: isEditing ? L10n.string("Update my details") : L10n.string("Save & build my chart"),
                            isLoading: form.isSaving
                        ) {
                            Task {
                                if await form.save() { await onSaved() }
                            }
                        }
                        .disabled(!form.canSave || form.isSaving)
                        .opacity(form.canSave ? 1 : 0.4)

                        if let onCancel {
                            Button("Cancel", action: onCancel)
                                .buttonStyle(BrutButtonStyle(kind: .quiet))
                                .frame(minHeight: 44)
                        } else {
                            Button("Sign out") { Task { await auth.signOut() } }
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
            .scrollDismissesKeyboard(.interactively)
        }
        .onChange(of: form.reviewFields) { _, _ in form.confirmed = false }
        .task {
            guard !didPrefill else { return }
            didPrefill = true
            if let initial {
                form.prefill(from: initial)
                if addingBirthTime { form.birthTimeKnown = true }
            } else if let name = AppleSignIn.rememberedName {
                form.firstName = name.first
                form.lastName = name.last
            }
        }
    }
    private func nameField(_ label: LocalizedStringKey, text: Binding<String>, type: UITextContentType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).eyebrow()
            TextField(label, text: text)
                .font(.brutBody(18)).foregroundStyle(Theme.fg)
                .textContentType(type).textInputAutocapitalization(.words)
                .autocorrectionDisabled().frame(minHeight: 44)
            BrutDivider(color: Theme.line)
        }
    }
}

/// Form state for intake, including the debounced birthplace lookup.
@Observable
@MainActor
final class IntakeStore {
    /// 1 January 1900. The fallback is the same instant as a Unix timestamp,
    /// for the calendar that somehow cannot produce it.
    static let earliestBirthDate = Calendar.current.date(from: DateComponents(year: 1900, month: 1, day: 1))
        ?? Date(timeIntervalSince1970: -2_208_988_800)

    var confirmed = false
    var avatar: SkyAvatar?
    private var original: BirthProfileDetails?
    var reviewFields: [String] {
        [firstName, lastName, String(birthDate.timeIntervalSince1970), String(birthTime.timeIntervalSince1970),
         String(birthTimeKnown), approxTime?.rawValue ?? "", place?.name ?? ""]
    }
    private var firstNameValid: Bool { firstName == original?.firstName || Self.validName(firstName, first: true) }
    private var lastNameValid: Bool { lastName == original?.lastName || Self.validName(lastName, first: false) }
    var namesValid: Bool { firstNameValid && lastNameValid }
    /// A name that has been typed and is not acceptable: the reason to show.
    /// An empty name is not a problem yet, only an incomplete form.
    var namesNeedAttention: Bool {
        (!firstName.isEmpty && !firstNameValid) || (!lastName.isEmpty && !lastNameValid)
    }
    var canSave: Bool { isComplete && namesValid && !isLoadingPhoto && (original != nil || confirmed) }

    static func cleanName(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The server's rule for a person's own name (`lib/profiles/name.ts`),
    /// word for word, so the form never refuses a name the server accepts.
    /// The one part left out is the check that a joiner sits between two
    /// letters of a script that uses joiners: it needs a script table, so the
    /// phone is looser there and the server has the last word.
    static func validName(_ raw: String, first: Bool) -> Bool {
        let name = cleanName(raw)
        guard !name.isEmpty, name.count <= 40,
              matches(allowed, name),
              !matches(filler, name), !matches(markRun, name)
        else { return false }
        let letters = name.unicodeScalars.filter { Self.letterCategories.contains($0.properties.generalCategory) }
        guard !letters.isEmpty else { return false }
        if first, letters.count < 2, letters.allSatisfy({ matches(latin, String($0)) }) { return false }
        if repeatsFourTimes(name.lowercased()) { return false }
        let lowered = name.lowercased()
        if lowered.split(separator: " ").contains(where: { $0.hasPrefix("www.") || matches(addressEnding, String($0)) }) { return false }
        if first, placeholders.contains(lowered) { return false }
        return true
    }

    private static let allowed = #"^[\p{L}\p{M} '.\x{2019}\x{200C}\x{200D}-]+$"#
    private static let filler = #"[\x{3164}\x{115F}\x{1160}\x{FFA0}]"#
    private static let markRun = #"\p{M}{7}"#
    private static let latin = #"\p{Script=Latin}"#
    private static let addressEnding = #"\p{L}{2}\.(com|net|org|info|biz|xyz|io|co|in|ly|app|dev|me|ru)$"#
    private static let placeholders: Set<String> = [
        "test", "testing", "tester", "asdf", "qwerty", "user", "admin", "null", "undefined", "anonymous", "unknown", "name", "firstname",
    ]
    private static let letterCategories: Set<Unicode.GeneralCategory> = [
        .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
    ]

    /// Matches through `NSString`: `String.range(of:options:.regularExpression)`
    /// drops some of the `\x{...}` escapes inside a character class (it never
    /// matched U+2019 or U+115F), and `NSString` reads the same pattern right.
    private static func matches(_ pattern: String, _ text: String) -> Bool {
        (text as NSString).range(of: pattern, options: .regularExpression).location != NSNotFound
    }

    /// One visible character with a letter in it, four or more times in a row.
    private static func repeatsFourTimes(_ name: String) -> Bool {
        var previous: Character?
        var run = 0
        for character in name {
            run = previous == character ? run + 1 : 1
            if run >= 4 && matches(#"\p{L}"#, String(character)) { return true }
            previous = character
        }
        return false
    }

    func choose(_ choice: SkyAvatar?) {
        photoItem = nil
        avatar = choice
        photoPreview = choice?.image
        photoJPEG = photoPreview?.avatarJPEG()
        errorMessage = nil
    }

    var firstName = ""
    var lastName = ""
    /// The age in the Terms, and `MIN_AGE` on the server. Saved people may be younger.
    static var latestOwnBirthDate: Date { Calendar.current.date(byAdding: .year, value: -13, to: Date()) ?? Date() }

    var birthDate = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()
    var birthTime = Calendar.current.date(from: DateComponents(hour: 12, minute: 0)) ?? Date()
    /// Off when they do not know their birth time: the picker gives way to
    /// an explanation and an optional rough part of day.
    var birthTimeKnown = true
    var approxTime: ApproxTime?
    var placeQuery = "" {
        didSet { scheduleSearch() }
    }
    var results: [GeoResult] = []
    var place: GeoResult?
    var isSearching = false
    var isSaving = false
    var errorMessage: String?

    /// Photo picking. `photoJPEG` stays nil unless a new image is chosen, which
    /// is what lets an edit keep the photo already on the profile.
    var photoItem: PhotosPickerItem? {
        didSet {
            guard photoItem != nil, photoItem != oldValue else { return }
            isLoadingPhoto = true
            Task { await loadPickedPhoto() }
        }
    }
    var photoPreview: UIImage?
    var photoJPEG: Data?
    var isLoadingPhoto = false
    var existingAvatarURL: URL?

    private var searchTask: Task<Void, Never>?

    /// Off for a saved person, whose last name is optional.
    var requiresLastName = true

    var isComplete: Bool {
        !firstName.trimmingCharacters(in: .whitespaces).isEmpty
            && (!requiresLastName || !lastName.trimmingCharacters(in: .whitespaces).isEmpty)
            && place != nil
    }

    /// Fills the form from saved details so editing starts where the user left
    /// off. The stored coordinates and timezone stand in for a fresh lookup —
    /// the birthplace has not moved.
    func prefill(from details: BirthProfileDetails) {
        original = details
        firstName = details.firstName
        lastName = details.lastName
        if let date = Self.dateFormatter.date(from: details.birthDate) { birthDate = date }
        // The picker only reads the time components, so the parsed reference
        // date can be used as-is.
        if let time = Self.timeFormatter.date(from: details.birthTimeShort) { birthTime = time }
        birthTimeKnown = details.isTimeKnown
        approxTime = details.isTimeKnown ? nil : ApproxTime(clock: details.birthTimeShort)
        place = GeoResult(
            name: details.placeName,
            lat: details.lat,
            lng: details.lng,
            timezone: details.timezone,
            country: ""
        )
        existingAvatarURL = details.avatarUrl.flatMap(URL.init(string:))
    }

    /// Fills in what a confirm card knows about someone; the rest is theirs to
    /// add. A place or date that could be read two ways is left to them.
    func prefill(from card: MatchCard) {
        firstName = card.name
        if let raw = card.birthDate, let date = Self.dateFormatter.date(from: raw) { birthDate = date }
        if let raw = card.birthTime, let time = Self.timeFormatter.date(from: raw) { birthTime = time }
        birthTimeKnown = card.timeKnown
        place = card.placeAmbiguous ? nil : card.places.first
    }

    private func loadPickedPhoto() async {
        guard let photoItem else { return }
        isLoadingPhoto = true
        defer { isLoadingPhoto = false }

        guard
            let data = try? await photoItem.loadTransferable(type: Data.self),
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

    func pick(_ result: GeoResult) {
        place = result
        results = []
        searchTask?.cancel()
    }

    func clearPlace() {
        place = nil
        placeQuery = ""
        results = []
    }

    /// Debounced so a typed city name is one request, not one per keystroke.
    private func scheduleSearch() {
        searchTask?.cancel()
        let query = placeQuery.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            let found = (try? await SancharaAPI.geocode(query)) ?? []
            guard !Task.isCancelled else { return }
            results = found
            isSearching = false
        }
    }

    func save() async -> Bool {
        guard canSave, !isSaving, let place else { return false }
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        var input = birthInput(for: place)
        input.photoJPEG = photoJPEG
        do {
            try await SancharaAPI.saveProfile(input)
            NotificationCenter.default.post(name: .birthDetailsSaved, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// The form as the API's birth fields. Shared by the account's own intake
    /// and by a saved person (`PersonFormView`), which adds its own label and
    /// relationship.
    func birthInput(for place: GeoResult) -> BirthProfileInput {
        BirthProfileInput(
            firstName: Self.cleanName(firstName),
            lastName: Self.cleanName(lastName),
            birthDate: Self.dateFormatter.string(from: birthDate),
            birthTime: birthTimeKnown ? Self.timeFormatter.string(from: birthTime) : (approxTime?.clock ?? "12:00"),
            placeName: place.name,
            lat: place.lat,
            lng: place.lng,
            timezone: place.timezone,
            birthTimeKnown: birthTimeKnown,
            birthTimeApprox: birthTimeKnown ? nil : approxTime?.rawValue
        )
    }

    /// The picked values are wall-clock at the birthplace, exactly as the web
    /// form sends them, so they are formatted in the device's own calendar.
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()
}
