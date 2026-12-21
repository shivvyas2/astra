import SwiftUI

/// Sign in and sign up.
///
/// The two are separate, labelled paths rather than the web's one "smart" form:
/// on a phone, being told "incorrect password" beats silently attempting to
/// create a second account. A device that has never signed in opens on sign-up.
struct AuthView: View {
    let identity: Namespace.ID
    /// Arriving from the introduction: the content rises in behind the logo
    /// as it travels into place.
    var entrance = false
    /// Built under the introduction while its logo holds alone: laid out
    /// at its final size, out of sight, with the logo left to the film. When
    /// this turns off the logo travels into place and the content rises in.
    var holding = false

    /// `startingMode` and `email` start the form part-way, for pictures of it.
    init(identity: Namespace.ID, entrance: Bool = false, holding: Bool = false, startingMode: Mode? = nil, email: String = "") {
        self.identity = identity
        self.entrance = entrance
        self.holding = holding
        _mode = State(initialValue: startingMode ?? (AuthStore.hasSignedInBefore ? .signIn : .signUp))
        _email = State(initialValue: email)
        // Under the film, laid out at the window's height from the start.
        // Only there: a window that is not the screen (a test's, Split View)
        // would be seeded wrong and laid out twice where it shows.
        _screenHeight = State(initialValue: holding ? Self.windowHeight : nil)
    }

    /// The key window's height inside its safe area, as the form will be
    /// given it, so the first layout is already the final one.
    private static var windowHeight: CGFloat? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) else { return nil }
        let height = window.bounds.height - window.safeAreaInsets.top - window.safeAreaInsets.bottom
        return height > 0 ? height : nil
    }
    enum Mode: String {
        case signUp
        case signIn

        var title: String { self == .signUp ? L10n.string("Create your account") : L10n.string("Welcome back") }
        var cta: String { self == .signUp ? L10n.string("Create account") : L10n.string("Sign in") }
    }

    /// Email with a password (or a code), or a phone number with a texted code.
    enum Method: String, CaseIterable {
        case email, phone
        var label: String { self == .email ? L10n.string("Email") : L10n.string("Phone") }
    }

    @Environment(AuthStore.self) private var auth
    /// A device that has signed in before opens on Sign in, any other on
    /// Create account.
    @State private var mode: Mode
    @State private var email = ""
    @State private var password = ""
    /// Remembered, so someone who signs in by phone finds the phone field again.
    @AppStorage("auth.method") private var method: Method = .email
    @State private var phoneCountry: PhoneCountry = .preferred
    @State private var phoneNumber = ""
    @State private var legalPage: LegalPage?
    /// "How Astrya works" plays the film over the form, which keeps what
    /// has been typed, and ends the same way the first run does.
    @State private var replaying = false
    @State private var risen = false
    /// The screen's height without the keyboard. The layout is chosen from
    /// this, so opening the keyboard never shrinks the logo or the gaps; what
    /// the keyboard covers is a scroll away instead.
    @State private var screenHeight: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var shapeCues
    /// Set just before the store moves us to sign-in on its own, so the
    /// "you already have an account" message survives that switch. Every
    /// other mode change is the person's doing and clears the messages.
    @State private var keepMessagesOnNextModeChange = false
    @FocusState private var focus: Field?

    private enum Field { case email, password, phone }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            // One screen: the layout tightens to the height there is. The
            // scroll view is only the safety net for the keyboard and the
            // accessibility text sizes; when everything fits it stays still.
            GeometryReader { space in
                let height = screenHeight ?? space.size.height
                let fit = AuthLayout(height: height)
                ScrollView {
                    // Exactly the content width: nothing in the column can
                    // widen it past the screen's edges.
                    form(fit)
                        .frame(width: max(0, min(420, space.size.width - 48)))
                        .reportFrame("column")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .modifier(NoTopEdgeBlur())
            }
            // Measured past the keyboard, so rotation and split view still
            // re-measure but the keyboard does not.
            .background {
                // Read on appearing too: the height seeded from the window
                // is replaced by the one actually given, if they differ.
                GeometryReader { measure in
                    Color.clear
                        .onAppear { screenHeight = measure.size.height }
                        .onChange(of: measure.size.height) { _, height in screenHeight = height }
                }
                .ignoresSafeArea(.keyboard)
            }
            .legalSheet($legalPage)
            .opacity(replaying ? 0 : 1)
            .allowsHitTesting(!replaying)
            .accessibilityHidden(replaying)

            if replaying {
                AstryaIntroView(identity: identity, onFinish: endReplay)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onAppear {
            if holding {
                // Rises in when the film lets go.
            } else if entrance {
                rise()
            } else {
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { risen = true }
            }
        }
        .onChange(of: holding) { _, stillHolding in
            if !stillHolding { rise() }
        }
        .onChange(of: auth.shouldSwitchToSignIn) { _, shouldSwitch in
            // Sign-up found an existing account and the password did not
            // match it: the sign-in form, with the email they typed, an empty
            // password field ready for the right one, and the message that
            // explains why.
            guard shouldSwitch, mode != .signIn else { return }
            keepMessagesOnNextModeChange = true
            mode = .signIn
            password = ""
            focus = .password
        }
        .onChange(of: method) { _, _ in
            auth.clearMessages()
            focus = nil
        }
        .onChange(of: mode) { _, _ in
            if keepMessagesOnNextModeChange {
                keepMessagesOnNextModeChange = false
            } else {
                auth.clearMessages()
            }
        }
    }

    /// Everything on the screen, top to bottom. Spare height is shared out
    /// evenly between the groups, each gap up to `maxGap`; the rest goes
    /// above and below, so the column stays one block, centred.
    private func form(_ fit: AuthLayout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: fit.top)

            ZStack {
                OrbitDecoration(color: Theme.fg.opacity(0.19))
                    .frame(width: fit.orbit.width, height: fit.orbit.height)
                    .reportFrame("orbit")
                    .rising(0, risen, reduceMotion)
                if replaying || holding {
                    // Held in place while the film has the logo.
                    Image("Logo").resizable().scaledToFit().frame(width: fit.logo).hidden()
                } else {
                    Image("Logo").resizable().scaledToFit()
                        .matchedGeometryEffect(id: "astrya", in: identity)
                        .frame(width: fit.logo)
                        .reportFrame("logo")
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel("Astrya")
                        // Arrives at full strength: the film's logo fades as
                        // this one takes over, so the pair never dims mid-way.
                        .transition(.identity)
                }
            }
            .frame(maxWidth: .infinity)
            // The orbit's planet rises a little above its frame: room for it,
            // clear of the status bar.
            .padding(.top, OrbitDecoration.overhang(in: fit.orbit))

            VStack(spacing: 0) {
                Text(mode.title)
                    .font(.system(fit.compact ? .title2 : .largeTitle, design: .serif))
                    .foregroundStyle(Theme.fg)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, fit.compact ? 0 : 4)
                Button(action: replay) {
                    Label("How Astrya works", systemImage: "play.circle")
                        .font(.brutBody(14)).foregroundStyle(Theme.accent)
                        .reportFrame("title.link")
                        .frame(maxWidth: .infinity, minHeight: fit.compact ? 32 : 44)
                }
                .buttonStyle(.plain)
                .disabled(auth.isWorking)
            }
            .rising(0, risen, reduceMotion)
            .reportFrame("title")

            // A message is a group like the others, as far from the title's
            // words above it as from the form below. The link above reaches
            // past its words; the message takes that space back.
            if let error = auth.errorMessage {
                gap(fit)
                BrutNotice(text: error)
                    .reportFrame("notice")
                    .padding(.top, -fit.linkSlack)
            }
            if let notice = auth.notice {
                gap(fit)
                BrutNotice(text: notice, tone: .info)
                    .reportFrame("notice")
                    .padding(.top, -fit.linkSlack)
            }

            gap(fit)

            VStack(alignment: .leading, spacing: fit.fields) {
                AppleSignInButton()

                // "or", as a choice: the rest of the form follows it.
                HStack(spacing: 10) {
                    BrutDivider(color: Theme.rule, thickness: 1)
                    MethodToggle(selection: $method)
                    BrutDivider(color: Theme.rule, thickness: 1)
                }

                if method == .phone {
                    phoneField
                } else {
                    emailFields(fit)
                }
            }
            .reportFrame("fields")
            .rising(1, risen, reduceMotion)

            gap(fit)

            VStack(spacing: 0) {
                SancharaPrimaryButton(
                    title: method == .phone ? L10n.string("Text me a code") : mode.cta,
                    isLoading: auth.isWorking, kind: .accent, action: submit
                )

                // The only way between the two forms.
                Button(action: switchMode) {
                    HStack(spacing: 5) {
                        Text(mode == .signUp ? L10n.string("Already have an account?") : L10n.string("New to Astrya?"))
                            .foregroundStyle(Theme.muted)
                        Text(mode == .signUp ? L10n.string("Sign in") : L10n.string("Create one"))
                            .foregroundStyle(Theme.fg).underline()
                    }
                    .font(.brutBody(15)).frame(maxWidth: .infinity, minHeight: fit.row)
                }
                .buttonStyle(.plain).disabled(auth.isWorking)
                if method == .email {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) { quietLinks(fit) }
                        VStack(alignment: .leading, spacing: 0) { quietLinks(fit) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .reportFrame("buttons")
            .rising(2, risen, reduceMotion)

            gap(fit, least: fit.compact ? 2 : 8)

            legalNote
                .reportFrame("legal")
                .rising(3, risen, reduceMotion)

            Spacer(minLength: 0)
        }
    }

    /// The space between two groups: at least `least`, at most `maxGap`.
    private func gap(_ fit: AuthLayout, least: CGFloat? = nil) -> some View {
        Spacer(minLength: 0)
            .frame(minHeight: least ?? fit.gap, maxHeight: fit.maxGap)
    }

    private func emailFields(_ fit: AuthLayout) -> some View {
        VStack(alignment: .leading, spacing: fit.fields) {
            SancharaField(
                placeholder: "you@email.com",
                text: $email,
                keyboard: .emailAddress,
                textContentType: .username,
                label: L10n.string("Email")
            )
            .focused($focus, equals: .email)

            VStack(alignment: .leading, spacing: fit.compact ? 4 : 8) {
                SancharaSecureField(
                    placeholder: L10n.string("password"),
                    text: $password,
                    textContentType: mode == .signUp ? .newPassword : .password,
                    label: L10n.string("Password")
                )
                .focused($focus, equals: .password)

                if mode == .signUp {
                    let tooShort = !password.isEmpty && password.count < AuthStore.minimumPasswordLength
                    HStack(spacing: 4) {
                        // Colour alone says "too short"; the
                        // setting adds the mark notices use.
                        if shapeCues && tooShort {
                            Image(systemName: "exclamationmark.circle.fill")
                                .accessibilityHidden(true)
                        }
                        Text("At least \(AuthStore.minimumPasswordLength) characters.")
                    }
                    .font(.brutMono(11, weight: .medium))
                    .foregroundStyle(tooShort ? Theme.ember : Theme.muted)
                }
            }
        }
    }

    /// Country on the left, number on the right, one underline under both,
    /// like the other fields.
    private var phoneField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Phone").eyebrow()
            HStack(spacing: 12) {
                Menu {
                    Picker(selection: $phoneCountry) {
                        ForEach(PhoneCountry.allCases) { country in
                            Text(verbatim: "\(country.flag)  \(country.name)  \(country.dialCode)").tag(country)
                        }
                    } label: { EmptyView() }
                } label: {
                    HStack(spacing: 6) {
                        Text(verbatim: phoneCountry.flag)
                        Text(verbatim: phoneCountry.dialCode)
                            .foregroundStyle(Theme.fg)
                        Image(systemName: "chevron.down")
                            .font(.scaled(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    .font(.scaled(size: 17))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(L10n.string("Country code, \(phoneCountry.name) \(phoneCountry.dialCode)"))

                Rectangle()
                    .fill(Theme.line)
                    .frame(width: Theme.lineWidth, height: 22)
                    .accessibilityHidden(true)

                TextField("", text: $phoneNumber, prompt: Text(verbatim: phoneCountry.placeholder).foregroundStyle(Theme.muted.opacity(0.8)))
                    .font(.scaled(size: 17))
                    .foregroundStyle(Theme.fg)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .focused($focus, equals: .phone)
                    .accessibilityLabel(L10n.string("Phone number"))
                    .onChange(of: phoneNumber) { _, typed in
                        // A pasted "+1 …" or "+91 …" picks its own country.
                        let trimmed = typed.trimmingCharacters(in: .whitespaces)
                        if trimmed.hasPrefix("+1"), phoneCountry != .unitedStates { phoneCountry = .unitedStates }
                        if trimmed.hasPrefix("+91"), phoneCountry != .india { phoneCountry = .india }
                    }
            }
            .padding(.vertical, 0)

            Rectangle()
                .fill(focus == .phone ? Theme.accent : Theme.line)
                .frame(height: focus == .phone ? 2 : 1)
                .animation(Theme.snap, value: focus)

            Text("We'll text you a \(AuthStore.codeLength)-digit code.")
                .font(.brutMono(11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
    }

    /// Covers every way in, Sign in with Apple included: continuing means
    /// agreeing, and both documents are one tap away.
    /// One line in every language: the largest size that fits, down to 9
    /// points. Only when even that is too wide (the largest text sizes) does
    /// it wrap, onto two balanced lines. Each link is its own button, 44
    /// points tall. VoiceOver reads the sentence once, whole, and offers the
    /// two documents as its actions.
    private var legalNote: some View {
        let parts = Self.legalParts(Self.legalSentence)
        return ViewThatFits(in: .horizontal) {
            legalLine(parts, size: 12)
            legalLine(parts, size: 11)
            legalLine(parts, size: 10)
            legalLine(parts, size: 9)
            legalLines(parts, size: 10)
        }
        // Two lines hold the sentence up to this size; past it the row stops
        // growing (the documents themselves follow the text size).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(maxWidth: .infinity, minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: parts.map(\.text).joined()))
        // VoiceOver lists the outermost action first: Terms, then Privacy.
        .accessibilityAction(named: Text(verbatim: LegalPage.privacy.title)) { legalPage = .privacy }
        .accessibilityAction(named: Text(verbatim: LegalPage.terms.title)) { legalPage = .terms }
    }

    private func legalLink(_ text: String, _ page: LegalPage) -> some View {
        Button { legalPage = page } label: {
            Text(verbatim: text).underline()
                .foregroundStyle(Theme.fg)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .reportFrame("legal.\(page.rawValue)")
    }

    private func legalLine(_ parts: [(text: String, page: LegalPage?)], size: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                // Spaces at the ends of a piece would be dropped; these keep
                // the words apart.
                let text = Self.keepingEdgeSpaces(part.text)
                if let page = part.page {
                    legalLink(text, page)
                } else {
                    Text(verbatim: text).foregroundStyle(Theme.muted)
                }
            }
        }
        .font(.brutBody(size))
        .lineLimit(1)
        .fixedSize()
    }

    /// The last resort: the sentence's words shared out over two lines.
    private func legalLines(_ parts: [(text: String, page: LegalPage?)], size: CGFloat) -> some View {
        WordFlow(spacing: 3, lineSpacing: 0) {
            ForEach(Array(Self.legalWords(parts).enumerated()), id: \.offset) { _, word in
                HStack(spacing: 0) {
                    ForEach(Array(word.enumerated()), id: \.offset) { _, piece in
                        if let page = piece.page {
                            legalLink(piece.text, page)
                        } else {
                            // As tall as the links, so every word sits on
                            // one line with them.
                            Text(verbatim: piece.text).foregroundStyle(Theme.muted)
                                .frame(minHeight: 44)
                        }
                    }
                }
                .fixedSize()
            }
        }
        .font(.brutBody(size))
    }

    /// The sentence as the units it may break between: each word on its own,
    /// each link whole, and anything written against a link (a full stop)
    /// kept with it.
    static func legalWords(_ parts: [(text: String, page: LegalPage?)]) -> [[(text: String, page: LegalPage?)]] {
        var words: [[(text: String, page: LegalPage?)]] = []
        var joinsLast = false
        for part in parts {
            if let page = part.page {
                if joinsLast, !words.isEmpty { words[words.count - 1].append((part.text, page)) } else { words.append([(part.text, page)]) }
                joinsLast = true
                continue
            }
            let pieces = part.text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            for (index, piece) in pieces.enumerated() {
                if index == 0, joinsLast, !part.text.hasPrefix(" "), !words.isEmpty {
                    words[words.count - 1].append((piece, nil))
                } else {
                    words.append([(piece, nil)])
                }
            }
            joinsLast = pieces.isEmpty ? joinsLast && part.text.isEmpty : !part.text.hasSuffix(" ")
        }
        return words
    }

    /// One translatable sentence with the two documents as markdown links,
    /// so each language can put them where its grammar wants them.
    static var legalSentence: String {
        func link(_ page: LegalPage) -> String { "[\(page.title)](\(page.url.absoluteString))" }
        return L10n.string("By continuing, you agree to the \(link(.terms)) and \(link(.privacy)).")
    }

    /// The legal sentence in pieces, cut at its links, in the language's order.
    static func legalParts(_ sentence: String) -> [(text: String, page: LegalPage?)] {
        guard let text = try? AttributedString(markdown: sentence) else { return [(sentence, nil)] }
        var parts: [(text: String, page: LegalPage?)] = []
        for run in text.runs {
            let piece = String(text[run.range].characters)
            let page = run.link.flatMap(LegalPage.init(url:))
            if page == nil, let last = parts.last, last.page == nil {
                parts[parts.count - 1].text += piece
            } else {
                parts.append((piece, page))
            }
        }
        return parts
    }

    private static func keepingEdgeSpaces(_ text: String) -> String {
        var text = text
        if text.hasPrefix(" ") { text = "\u{00A0}" + text.dropFirst() }
        if text.hasSuffix(" ") { text = text.dropLast() + "\u{00A0}" }
        return text
    }

    private var codeLabel: String {
        mode == .signUp ? L10n.string("Or sign up with an email code") : L10n.string("Email me a code instead")
    }

    /// Under the form: a reset when signing in, and a code in place of a password.
    @ViewBuilder private func quietLinks(_ fit: AuthLayout) -> some View {
        if mode == .signIn {
            Button(L10n.string("Forgot password?")) {
                focus = nil
                Task { await auth.sendResetCode(email: email) }
            }
            .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
            // Wraps rather than run past the edge at the largest text sizes.
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: fit.row)
        }
        Button(codeLabel) {
            focus = nil
            Task { await auth.sendEmailCode(email: email) }
        }
        .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: fit.row)
    }

    private func replay() {
        focus = nil
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { risen = false }
        withAnimation(.easeInOut(duration: 0.35)) { replaying = true }
    }

    private func endReplay() {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.4) : .spring(duration: 0.7, bounce: 0.12)) {
            replaying = false
        }
        rise()
    }

    /// The content rises in, top to bottom, while the logo travels; a gentle
    /// tap as the logo lands.
    private func rise() {
        risen = true
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 350 : 620))
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
        }
    }

    private func switchMode() {
        // `onChange(of: mode)` clears the messages.
        mode = mode == .signUp ? .signIn : .signUp
    }

    private func submit() {
        focus = nil
        if method == .phone {
            Task { await auth.sendPhoneCode(country: phoneCountry, number: phoneNumber) }
            return
        }
        Task {
            switch mode {
            case .signUp: await auth.signUp(email: email, password: password)
            case .signIn: await auth.signIn(email: email, password: password)
            }
        }
    }
}

/// Where a six-digit code is entered — for passwordless sign-in, and for
/// confirming an address after a password sign-up.
struct VerifyCodeView: View {
    let destination: AuthStore.CodeDestination

    @Environment(AuthStore.self) private var auth
    @State private var code = ""
    /// The last code sent off by itself, so one that failed is not sent twice.
    @State private var tried = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Atmosphere(mood: .dusk)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Spacer(minLength: 0)
                        OrbitDecoration(color: Theme.fg.opacity(0.3))
                            .frame(width: 150, height: 110)
                    }
                    .padding(.top, 24)

                    Text(eyebrow).eyebrow()

                    Text("Enter your code")
                        .brutHeading(40)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)

                    Text(sentLine)
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)

                    // Redrawn each second for the countdowns, and only here.
                    SwiftUI.TimelineView(.periodic(from: .now, by: 1)) { tick in
                        entry(at: tick.date)
                    }
                    .padding(.top, 32)

                    Spacer(minLength: 40)
                }
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear { focused = true }
    }

    private var pending: PendingCode { auth.pendingCode ?? PendingCode(destination: destination) }

    @ViewBuilder
    private func entry(at now: Date) -> some View {
        let pending = pending
        let locked = pending.lockedFor(at: now)
        let expired = pending.isExpired(at: now)
        let resendIn = pending.resendIn(at: now)
        VStack(alignment: .leading, spacing: 0) {
            Text("Code").eyebrow()
            boxes(disabled: locked > 0 || expired || auth.isWorking)
                .padding(.top, 10)
            Group {
                if expired {
                    Text("This code has expired. Send a new one.")
                } else if pending.sentAt != nil {
                    Text(verbatim: L10n.string("Code expires in \(PendingCode.clock(pending.expiresIn(at: now)))"))
                        .monospacedDigit()
                }
            }
            .font(.brutBody(13))
            .foregroundStyle(Theme.muted)
            .padding(.top, 10)

            if locked > 0 {
                BrutNotice(text: L10n.string("Too many tries. You can try again in \(PendingCode.clock(locked))."))
                    .padding(.top, 16)
            } else if let error = auth.errorMessage {
                BrutNotice(text: pending.tries > 0 && pending.triesLeft > 0
                    ? error + " " + L10n.string("Tries left: \(pending.triesLeft).")
                    : error)
                    .padding(.top, 16)
            } else if let notice = auth.notice {
                BrutNotice(text: notice, tone: .info)
                    .padding(.top, 16)
            }

            SancharaPrimaryButton(title: L10n.string("Continue"), isLoading: auth.isWorking) { submit(code) }
                .disabled(code.count < AuthStore.codeLength || locked > 0 || expired || auth.isWorking)
                .opacity(code.count < AuthStore.codeLength || locked > 0 || expired ? 0.4 : 1)
                .padding(.top, 24)
            SancharaSecondaryButton(title: resendIn > 0
                ? L10n.string("Send a new code in \(PendingCode.clock(resendIn))")
                : L10n.string("Send a new code")) {
                Task {
                    await auth.resendCode()
                    code = ""
                    tried = ""
                    focused = true
                }
            }
            .disabled(resendIn > 0 || auth.isWorking)
            .opacity(resendIn > 0 ? 0.5 : 1)
            .padding(.top, 10)

            if pending.isStuck {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Still no luck?")
                        .font(.brutTitle(16))
                        .foregroundStyle(Theme.fg)
                    Text(pending.isPhone
                        ? L10n.string("Check that the number above is right and has signal. You can also sign in by email or with Apple.")
                        : L10n.string("Check spam and promotions, and that the address above is right. You can also sign in by phone or with Apple."))
                        .font(.brutBody(14))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Other ways to sign in") { auth.leaveCodeScreen() }
                        .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
                        .frame(minHeight: 44)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .brutBordered()
                .padding(.top, 20)
            } else if !pending.isPhone {
                Text("Nothing there? Check spam, or send a new code.")
                    .font(.brutBody(13))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 16)
            }

            Button(pending.isPhone ? L10n.string("Use a different number") : L10n.string("Use a different email")) {
                auth.leaveCodeScreen()
            }
            .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
            .frame(minHeight: 44)
            .padding(.top, 12)
        }
        .onChange(of: locked == 0) { _, open in
            if open { focused = true }
        }
    }

    /// Six boxes over one real field, so typing, pasting and the code iOS
    /// offers above the keyboard all work.
    private func boxes(disabled: Bool) -> some View {
        let digits = Array(code)
        return HStack(spacing: 8) {
            ForEach(0..<AuthStore.codeLength, id: \.self) { index in
                let here = focused && !disabled && index == min(digits.count, AuthStore.codeLength - 1)
                Text(index < digits.count ? String(digits[index]) : " ")
                    .font(.brutMono(26, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(here ? Theme.accent.opacity(0.1) : Theme.fg.opacity(0.03))
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(here ? Theme.accent : index < digits.count ? Theme.fg : Theme.line, lineWidth: here ? 1.5 : 1)
                    }
            }
        }
        .accessibilityHidden(true)
        .opacity(disabled && !auth.isWorking ? 0.5 : 1)
        .overlay {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                // iOS offers the code from the email or text above the keyboard.
                .textContentType(.oneTimeCode)
                .focused($focused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .disabled(disabled)
                .accessibilityLabel("Code")
                .onChange(of: code) { _, entered in
                    let digits = AuthStore.normalizedCode(entered)
                    if digits != entered { code = digits }
                    // Six digits is the whole code; making them press a
                    // button as well would be ceremony.
                    if digits.count == AuthStore.codeLength, digits != tried { submit(digits) }
                }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    private func submit(_ digits: String) {
        tried = digits
        focused = false
        Task {
            if await auth.verifyCode(digits) {
                code = ""
                tried = ""
                focused = true
            }
        }
    }

    private var eyebrow: String {
        switch destination {
        case .phone: L10n.string("Check your messages")
        case .email(_, .signIn): L10n.string("Check your email")
        case .email(_, .confirmSignUp): L10n.string("Confirm your email")
        case .email(_, .resetPassword): L10n.string("Reset password")
        }
    }

    private var sentLine: String {
        switch destination {
        case .phone(let phone):
            L10n.string("We texted a \(AuthStore.codeLength)-digit code to \(PhoneCountry.display(phone)).")
        case .email(let email, _):
            L10n.string("We sent a \(AuthStore.codeLength)-digit code to \(email).")
        }
    }
}

private extension View {
    /// One step of the form's entrance: it rises a little and fades in,
    /// 0.08 s after the step above it. Under Reduce Motion it only fades.
    func rising(_ step: Int, _ risen: Bool, _ reduceMotion: Bool) -> some View {
        opacity(risen ? 1 : 0)
            .offset(y: risen || reduceMotion ? 0 : 18)
            .animation(reduceMotion ? .easeInOut(duration: 0.4)
                       : .spring(duration: 0.55, bounce: 0.1).delay(0.2 + 0.08 * Double(step)), value: risen)
    }
}

/// The form's spacing for the height the screen has. Short phones (an
/// iPhone SE has about 647 points under the status bar) get a smaller logo
/// and title and tighter gaps, so nothing has to scroll.
struct AuthLayout {
    let height: CGFloat
    var compact: Bool { height < 720 }
    var top: CGFloat { compact ? 4 : 8 }
    var logo: CGFloat { compact ? 48 : 80 }
    var orbit: CGSize { compact ? CGSize(width: 124, height: 60) : CGSize(width: 204, height: 112) }
    /// The least space between two groups.
    var gap: CGFloat { compact ? 6 : 12 }
    var fields: CGFloat { compact ? 8 : 14 }
    /// Rows of text that are buttons: never under 36 points tall.
    var row: CGFloat { compact ? 36 : 44 }
    /// How far the "How Astrya works" row reaches below its words.
    var linkSlack: CGFloat { compact ? 7 : 13 }
    /// The most a gap between two groups grows to; spare height beyond it
    /// goes above and below the whole column.
    var maxGap: CGFloat { compact ? 24 : 36 }
}

/// No soft blur at the top of the form: there is no bar there, and on a
/// short phone the logo sits close enough to the top for iOS 26's edge
/// effect to smear it.
private struct NoTopEdgeBlur: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

/// Where parts of a screen were laid out, by name, in window coordinates.
struct LaidOutFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Reports this view's frame under `name` (see `LaidOutFrames`), for
    /// the tests. Release builds measure nothing.
    @ViewBuilder func reportFrame(_ name: String) -> some View {
        #if DEBUG
        background {
            GeometryReader { geo in
                Color.clear.preference(key: LaidOutFrames.self, value: [name: geo.frame(in: .global)])
            }
        }
        #else
        self
        #endif
    }
}

/// Email or Phone, sitting in the "or" rule under Sign in with Apple. Small on
/// purpose: it picks the field below, it is not a second set of tabs.
struct MethodToggle: View {
    @Binding var selection: AuthView.Method

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AuthView.Method.allCases, id: \.self) { method in
                let active = method == selection
                Button {
                    withAnimation(Theme.snap) { selection = method }
                } label: {
                    Text(method.label)
                        .font(.brutMono(12, weight: .semibold))
                        .foregroundStyle(active ? Theme.ink : Theme.muted)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 30)
                        .background(Capsule().fill(active ? Theme.fg : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("Continue with \(method.label)"))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .overlay(Capsule().strokeBorder(Theme.line, lineWidth: Theme.lineWidth))
        .fixedSize()
    }
}
