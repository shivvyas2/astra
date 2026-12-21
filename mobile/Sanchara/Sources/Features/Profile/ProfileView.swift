import PhotosUI
import SwiftUI
import UIKit

/// Birth details, the kundli, and account controls — the native counterpart of
/// `app/(app)/app/profile/page.tsx`.
struct ProfileView: View {
    let profile: ProfileStore
    /// True when this view is a tab rather than a sheet: no Done button, no
    /// inline title, the "Hello," hero as the screen's header, and no "View
    /// your kundli" button because the Kundli tab is one tap away.
    var embedded = false
    /// Opens with the photo picker already showing, from the Today card.
    var startWithPhotoPicker = false

    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var showKundli = false
    /// The kundli as a sheet shows only the birth chart, which needs no set.
    @State private var chartSets = ChartSetStore()
    @State private var kundli: SharePayload?
    @State private var isPreparingKundli = false
    @State private var confirmDelete = false
    @State private var changingPassword = false
    @State private var legalPage: LegalPage?
    /// Nil until the person picks a chip; the app then follows iOS's language.
    @AppStorage(ReadingLanguage.storageKey) private var chosenLanguage: ReadingLanguage?
    @AppStorage(NameScript.storageKey) private var chosenNames: NameScript?
    @State private var languageError: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var photoPickerOnOpen = PhotoPickerOnOpen()
    @State private var isUploadingPhoto = false
    @State private var isDeleting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Atmosphere(mood: .dusk)
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        if !ProfileCompleteness(details: profile.details).isComplete {
                            BrutNotice(text: L10n.string("Profile incomplete: add a photo"))
                        }

                        if embedded || profile.details != nil {
                            hero(profile.details)
                        }

                        if let details = profile.details {
                            detailTable(details)
                        }

                        VStack(spacing: 12) {
                            if !embedded {
                                // The kundli leads when this is a sheet. In the
                                // tab bar the Kundli tab is one tap away, so a
                                // button here would only compete with it. The
                                // PDF is still reachable from inside the chart.
                                SancharaPrimaryButton(title: L10n.string("View your kundli")) {
                                    showKundli = true
                                }
                                .disabled(profile.chart == nil)
                                .opacity(profile.chart == nil ? 0.5 : 1)
                            }

                            SancharaPrimaryButton(title: L10n.string("Edit birth details"), kind: .secondary) {
                                isEditing = true
                            }

                            if profile.chart == nil {
                                SancharaPrimaryButton(
                                    title: L10n.string("Download kundli (PDF)"),
                                    isLoading: isPreparingKundli,
                                    kind: .secondary
                                ) {
                                    Task { await prepareKundli() }
                                }
                            }
                        }

                        if let errorMessage {
                            BrutNotice(text: errorMessage)
                        }

                        languageBlock

                        chartNamesBlock
                        homeBlock
                        accessibilityBlock
                        memoryBlock
                        if PlusStore.isEnabled { PlanRow() }
                        AppIconPicker()
                        helpBlock
                        suggestionsBlock
                        accountBlock
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 24)
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity)
                }
            }
            .clearsTabBar(active: embedded)
            .navigationTitle(embedded ? "" : L10n.string("Your profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                            .font(.scaled(size: 14, weight: .bold))
                            .foregroundStyle(Theme.fg)
                    }
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
        .presentationBackground(Theme.bg)
        .sheet(isPresented: $changingPassword) {
            NewPasswordView(canSkip: false) { changingPassword = false }
        }
        .sheet(isPresented: $isEditing) {
            IntakeView(initial: profile.details, onCancel: { isEditing = false }) {
                await profile.load()
                isEditing = false
            }
        }
        .sheet(item: $kundli) { payload in
            ShareSheet(items: [payload.url])
        }
        .sheet(isPresented: $showKundli) {
            if let details = profile.details, let chart = profile.chart {
                KundliView(details: details, chart: chart, store: chartSets, selection: .constant(.birth))
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images, photoLibrary: .shared())
        .task {
            // Wait for the sheet to finish presenting: a picker asked for
            // during the transition is silently dropped. The sleep throws if
            // the sheet closes first, so nothing opens over nothing.
            guard startWithPhotoPicker else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            if photoPickerOnOpen.shouldOpen(requested: startWithPhotoPicker) { showPhotoPicker = true }
        }
        .onChange(of: photoItem) { _, item in
            guard item != nil else { return }
            Task { await uploadPickedPhoto() }
        }
        .legalSheet($legalPage)
        .alert(L10n.string("Delete your account?"), isPresented: $confirmDelete) {
            Button(L10n.string("Cancel"), role: .cancel) {}
            Button(L10n.string("Delete"), role: .destructive) { Task { await deleteAccount() } }
        } message: {
            Text(L10n.string("This permanently removes your chart, readings, and alerts. It cannot be undone."))
        }
    }

    /// "Hello, Asha" with the round photo beside it, sitting on an orbit — the
    /// reference's "Hello Taurus," hero. In the tab it is the screen's header.
    private func hero(_ details: BirthProfileDetails?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("You").eyebrow()
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Hello,")
                            .brutHeading(44)
                        if let first = details?.firstName, !first.isEmpty {
                            Text(first)
                                .font(.brutDisplay(44))
                                .tracking(-44 * 0.035)
                                .foregroundStyle(Theme.accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let details {
                    ZStack {
                        OrbitDecoration(color: Theme.fg.opacity(0.3))
                            .frame(width: 140, height: 140)
                        avatarPicker(details)
                    }
                    .frame(width: 140, height: 140)
                }
            }

            Text(
                embedded
                    ? "Your birth details, photo and account."
                    : "Changing your birth data recomputes your chart."
            )
            .font(.brutBody(15))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func avatarPicker(_ details: BirthProfileDetails) -> some View {
        // Changing the photo is its own one-tap action here. Routing it
        // through the birth-details form would mean re-submitting a chart
        // to swap a picture.
        PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
            AvatarCircle(
                image: nil,
                url: details.avatarUrl.flatMap(URL.init(string:)),
                isLoading: isUploadingPhoto
            )
            .contentShape(Circle())
        }
        .buttonStyle(DipButtonStyle())
        .disabled(isUploadingPhoto)
        .accessibilityLabel(details.avatarUrl == nil ? L10n.string("Add a profile photo") : L10n.string("Change profile photo"))
    }

    private func detailTable(_ details: BirthProfileDetails) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Birth details").eyebrow()
                .padding(.bottom, 4)
            BrutDivider()
            DataRow(label: L10n.string("Born"), value: formattedBirth(details), valueSize: 20)
            DataRow(label: L10n.string("Place"), value: details.placeName, valueSize: 20)
            DataRow(label: L10n.string("Timezone"), value: details.timezone, valueSize: 20)
        }
    }

    /// The one language setting: the app's own words and the readings both
    /// follow it. Saved on the server, since the morning and evening readings
    /// and alerts are written there.
    private var languageBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Language").eyebrow()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ReadingLanguage.allCases) { option in
                        BrutChip(text: option.label, active: language == option) {
                            choose(option)
                        }
                        .accessibilityAddTraits(language == option ? .isSelected : [])
                    }
                }
            }
            Text(languageError ?? L10n.string("The app, your readings, alerts and notifications all use this language. Sanskrit terms keeps English but uses Surya, Mesha, bhava and so on."))
                .font(.brutBody(13))
                .foregroundStyle(languageError == nil ? Theme.muted : Theme.ember)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task {
            // The server's answer wins: it may have been changed on the web.
            // An English answer before anything was chosen here is only the
            // server's default, so the app keeps following iOS's language.
            if let saved = try? await SancharaAPI.readingLanguage(),
               chosenLanguage != nil || saved != .english {
                adopt(saved)
            }
        }
    }

    /// The names charts are drawn with, apart from the language: anyone can
    /// read in English beside a chart in Hindi.
    private var chartNamesBlock: some View {
        let current = chosenNames ?? .followingLanguage
        return VStack(alignment: .leading, spacing: 10) {
            Text("Chart names").eyebrow()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(NameScript.allCases) { option in
                        BrutChip(text: option.label, active: current == option) { chosenNames = option }
                            .accessibilityAddTraits(current == option ? .isSelected : [])
                    }
                }
            }
            Text(verbatim: "\(ChartPlanet.name(english: "Sun", in: current)), \(Rashi.mesha.name(in: current)). \(L10n.string("How planets and signs are written on your charts. Your readings keep their own language."))")
                .font(.brutBody(13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The chosen chip, or the one matching the language the app is showing.
    private var language: ReadingLanguage {
        chosenLanguage ?? ReadingLanguage(uiCode: AppLanguage.shared.code)
    }

    private func choose(_ option: ReadingLanguage) {
        guard option != chosenLanguage else { return }
        let previous = chosenLanguage
        adopt(option)
        languageError = nil
        Task {
            do {
                try await SancharaAPI.setReadingLanguage(option)
            } catch {
                adopt(previous ?? .english)
                if previous == nil { chosenLanguage = nil }
                languageError = L10n.string("Couldn't save the language. Try again in a moment.")
            }
        }
    }

    /// Stores the language and switches the app and the widgets to it. Chart
    /// names follow it too, unless they were chosen.
    private func adopt(_ option: ReadingLanguage) {
        chosenLanguage = option
        AppLanguage.shared.apply(code: option.uiCode)
        WidgetRefresh.reloadAll()
    }

    /// Where they live now: today's sky is read there, the chart stays at birth.
    private var homeBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Where you live").eyebrow()
                .padding(.bottom, 4)
            BrutDivider()
            NavigationLink {
                HomePlaceView()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Where you live now")
                            .font(.scaled(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                        Text("Today's sky and reading times follow your city. Your chart stays at birth.")
                            .font(.brutBody(13))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            BrutDivider()
        }
    }

    /// Text size, motion, contrast and shape cues, on top of iOS's own.
    private var accessibilityBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Accessibility").eyebrow()
                .padding(.bottom, 4)
            BrutDivider()
            NavigationLink {
                AccessibilitySettingsView()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Text size and display")
                            .font(.scaled(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                        Text("Larger text, less motion, more contrast.")
                            .font(.brutBody(13))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            BrutDivider()
        }
    }

    /// What readings remember about the person's life, and the way to
    /// read or delete it.
    private var memoryBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Memory").eyebrow()
                .padding(.bottom, 4)
            BrutDivider()
            NavigationLink {
                KnowledgeView()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("What Astrya knows")
                            .font(.scaled(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                        Text("Facts from your readings that make them personal. Delete any.")
                            .font(.brutBody(13))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows what Astrya has learned from your readings")
            BrutDivider()
        }
    }

    private var helpBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Help").eyebrow()
                .padding(.bottom, 4)
            BrutDivider()
            Button {
                WelcomeTour.reset()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Replay the tutorial")
                            .font(.scaled(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                        Text("What each tab is for, in a minute.")
                            .font(.brutBody(13))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.scaled(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the welcome tour again")
            BrutDivider()
            legalRow(.privacy)
            BrutDivider()
            legalRow(.terms)
            BrutDivider()
        }
    }

    private var suggestionsBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Suggestions").eyebrow()
            Text(SuggestionEngine.onDeviceStatus)
                .font(.brutBody(14))
                .foregroundStyle(Theme.fg)
            Text("Follow-up questions are written by Apple Intelligence on this device. Your readings are not sent anywhere for them.")
                .font(.brutBody(12))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutBordered()
    }

    /// A Help row that opens one of the legal pages in a sheet.
    private func legalRow(_ page: LegalPage) -> some View {
        Button { legalPage = page } label: {
            HStack(spacing: 12) {
                Text(page.title)
                    .font(.scaled(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.scaled(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var accountBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Account").eyebrow()

            // Opens the listing's review page: a rating, or a concern, in one tap.
            Link(destination: AppRating.writeReviewURL) {
                Text("Rate Astrya on the App Store")
            }
            .buttonStyle(BrutButtonStyle(kind: .secondary))

            Button("Change password") { changingPassword = true }
                .buttonStyle(BrutButtonStyle(kind: .secondary))

            Button("Sign out") {
                Task {
                    await auth.signOut()
                    dismiss()
                }
            }
            .buttonStyle(BrutButtonStyle(kind: .secondary))

            VStack(alignment: .leading, spacing: 2) {
                Button {
                    confirmDelete = true
                } label: {
                    Text("Delete my account")
                        .foregroundStyle(Theme.ember)
                }
                .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
                .frame(minHeight: 44)
                .disabled(isDeleting)

                Text("Deleting removes your chart, readings, and alerts permanently.")
                    .font(.brutBody(12))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    /// "15 June 1995 at 10:30" — the birth moment as it was where they were born.
    private func formattedBirth(_ details: BirthProfileDetails) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: details.birthDate) else {
            return L10n.string("\(details.birthDate) at \(details.birthTimeShort)")
        }
        return L10n.string("\(L10n.longDate(date)) at \(details.birthTimeShort)")
    }

    /// Sends the new photo with the birth details already on file, because the
    /// route takes the profile as a whole and only replaces the avatar when a
    /// photo part is present.
    private func uploadPickedPhoto() async {
        guard let item = photoItem, let details = profile.details else { return }
        isUploadingPhoto = true
        errorMessage = nil
        defer {
            isUploadingPhoto = false
            photoItem = nil
        }

        guard
            let data = try? await item.loadTransferable(type: Data.self),
            let image = UIImage(data: data),
            let jpeg = image.avatarJPEG()
        else {
            errorMessage = L10n.string("That image could not be read. Try another.")
            return
        }

        do {
            try await SancharaAPI.saveProfile(
                BirthProfileInput(keeping: details, photoJPEG: jpeg)
            )
            await profile.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func prepareKundli() async {
        guard !isPreparingKundli else { return }
        isPreparingKundli = true
        errorMessage = nil
        defer { isPreparingKundli = false }
        do {
            let data = try await SancharaAPI.kundliPDF()
            let name = (profile.details?.firstName ?? "astrya").lowercased()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-kundli.pdf")
            try data.write(to: url, options: .atomic)
            kundli = SharePayload(url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteAccount() async {
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }
        do {
            try await SancharaAPI.deleteAccount()
            await auth.signOut()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct SharePayload: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// The system share sheet, for handing the kundli PDF to Files, Mail, or print.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
