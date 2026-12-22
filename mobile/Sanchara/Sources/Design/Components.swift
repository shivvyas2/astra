import SwiftUI

// MARK: - Surfaces

/// An outlined block: a one-point line around a faint fill.
///
/// Cards in this look are drawn, not filled — the colour field behind a
/// screen shows through them. `shadow` is accepted and ignored: an earlier,
/// blockier style drew a hard offset shadow, and call sites still say which
/// colour they wanted it.
struct BrutSurface: ViewModifier {
    var fill: Color = Theme.fg.opacity(0.04)
    var line: Color = Theme.line
    var shadow: Color? = nil
    var radius: CGFloat = Theme.cardRadius
    var lineWidth: CGFloat = Theme.lineWidth

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(fill)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(line, lineWidth: lineWidth)
                }
            }
    }
}

extension View {
    /// A card: large radius, quiet outline, see-through fill.
    func brutCard(
        fill: Color = Theme.fg.opacity(0.04),
        line: Color = Theme.line,
        shadow: Color? = nil,
        radius: CGFloat = Theme.cardRadius
    ) -> some View {
        modifier(BrutSurface(fill: fill, line: line, shadow: shadow, radius: radius))
    }

    /// A smaller outlined block — rows, tiles, inset panels.
    func brutBordered(
        fill: Color = Theme.fg.opacity(0.04),
        line: Color = Theme.line,
        radius: CGFloat = Theme.cornerRadius,
        lineWidth: CGFloat = Theme.lineWidth
    ) -> some View {
        modifier(BrutSurface(fill: fill, line: line, shadow: nil, radius: radius, lineWidth: lineWidth))
    }
}

/// A one-point rule.
struct BrutDivider: View {
    var color: Color = Theme.rule
    var thickness: CGFloat = 1

    var body: some View {
        Rectangle().fill(color).frame(height: thickness)
    }
}

// MARK: - Atmosphere

/// The colour field behind a screen: the ground, with two soft washes of
/// colour. Static radial gradients, no blur and no animation, so it costs
/// nothing to scroll over.
struct Atmosphere: View {
    enum Mood {
        /// Warm: the Ask tab and anything Vedic.
        case ember
        /// Cool: the timeline and anything Western.
        case violet
        /// The accent: Today.
        case lime
        /// Both washes, quietly: the kundli, the profile, sign-in.
        case dusk
        /// Just the ground.
        case plain
        /// First light: a low peach-ember glow along the top edge, falling
        /// into teal-black at the foot. Today, and nowhere else.
        case dawn
    }

    var mood: Mood = .dusk

    var body: some View {
        ZStack {
            Theme.bg
            if mood == .dawn {
                DawnField()
            } else if mood != .plain {
                GeometryReader { geo in
                    let side = max(geo.size.width, geo.size.height)
                    ZStack {
                        RadialGradient(
                            colors: [top.opacity(0.34), top.opacity(0)],
                            center: UnitPoint(x: 0.9, y: 0.02),
                            startRadius: 0,
                            endRadius: side * 0.55
                        )
                        RadialGradient(
                            colors: [bottom.opacity(0.22), bottom.opacity(0)],
                            center: UnitPoint(x: 0.0, y: 0.95),
                            startRadius: 0,
                            endRadius: side * 0.5
                        )
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var top: Color {
        switch mood {
        case .ember: Theme.ember
        case .violet: Theme.violet
        case .lime: Theme.accent.opacity(0.7)
        case .dusk: Theme.violet
        case .plain, .dawn: .clear
        }
    }

    private var bottom: Color {
        switch mood {
        case .ember: Theme.violet
        case .violet: Theme.ember
        case .lime: Theme.violet
        case .dusk: Theme.ember
        case .plain, .dawn: .clear
        }
    }
}

extension Atmosphere {
    /// The dawn field's colours and strengths, public so the contrast test
    /// can composite the brightest point and check bone text against it.
    enum Dawn {
        /// Pale peach: the sky right at the horizon.
        static let peach = Color(hex: 0xF6C9A8)
        static let peachRGB: (Double, Double, Double) = (0xF6, 0xC9, 0xA8)
        /// Deep teal: the ground the light has not reached.
        static let teal = Color(hex: 0x0E3A38)
        /// Peak opacities. Kept low on purpose: at full strength the top of the
        /// screen would sit under bone text at well under 4.5:1.
        static let emberPeak: Double = 0.26
        static let peachPeak: Double = 0.10
        static let tealPeak: Double = 0.55
    }
}

/// The dawn field itself: two linear washes and one radial glow, all static.
private struct DawnField: View {
    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height)
            ZStack {
                // Teal-black rising from the foot of the screen.
                LinearGradient(
                    stops: [
                        .init(color: Atmosphere.Dawn.teal.opacity(0), location: 0.45),
                        .init(color: Atmosphere.Dawn.teal.opacity(Atmosphere.Dawn.tealPeak), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                // Ember glow centred just above the top edge.
                RadialGradient(
                    colors: [Theme.ember.opacity(Atmosphere.Dawn.emberPeak), Theme.ember.opacity(0)],
                    center: UnitPoint(x: 0.5, y: -0.04),
                    startRadius: 0,
                    endRadius: side * 0.5
                )
                // A thin band of peach right along the top, gone by a fifth
                // of the way down — before the first line of a header.
                LinearGradient(
                    stops: [
                        .init(color: Atmosphere.Dawn.peach.opacity(Atmosphere.Dawn.peachPeak), location: 0),
                        .init(color: Atmosphere.Dawn.peach.opacity(0), location: 0.2),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }
}

/// The Astra mark: the app icon's lit orange disc and its corona, drawn
/// small. It stands in wherever a screen wants a glint beside a headline.
/// The corona is a static radial gradient that spills past `size` without
/// taking layout space, so it costs nothing to scroll over.
struct AstraMark: View {
    var size: CGFloat = 16
    var glow = true

    var body: some View {
        ZStack {
            if glow {
                Circle()
                    .fill(RadialGradient(
                        colors: [Theme.ember.opacity(0.45), Theme.ember.opacity(0)],
                        center: .center,
                        startRadius: size * 0.3,
                        endRadius: size
                    ))
                    .frame(width: size * 2, height: size * 2)
            }
            // The icon's disc: warm at the top, deeper toward the bottom.
            Circle()
                .fill(LinearGradient(
                    colors: [Color(hex: 0xFF7E4E), Color(hex: 0xB9502F)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .frame(width: size, height: size)
            // The bright limb along the upper edge, fading by the equator.
            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [Theme.fg.opacity(0.85), Theme.fg.opacity(0)],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: max(0.75, size * 0.03)
                )
                .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A tilted orbit with a planet on it. Decoration only.
///
/// The planet is placed by the ellipse's own equation, so it sits exactly on
/// the line at any size, and the line fades away behind it like a trail: it
/// reads as something moving rather than a dot dropped near a ring.
struct OrbitDecoration: View {
    var color: Color = Theme.fg.opacity(0.35)

    /// The orbit's tilt, and where on it the planet is (0° is the right-hand
    /// end of the ellipse, negative is up).
    private static let tilt = Angle.degrees(-28)
    private static let position = Angle.degrees(-38)

    /// How far the planet, glow aside, rises above the top of a frame of
    /// this size.
    static func overhang(in size: CGSize) -> CGFloat {
        let a = size.width / 2, b = size.height * 0.31
        let x = a * cos(position.radians), y = b * sin(position.radians)
        let centre = size.height / 2 + x * sin(tilt.radians) + y * cos(tilt.radians)
        return max(0, 4.5 - centre)
    }

    var body: some View {
        GeometryReader { geo in
            let a = geo.size.width / 2
            let b = geo.size.height * 0.31
            let t = Self.position.radians
            let x = a * cos(t), y = b * sin(t)
            let r = Self.tilt.radians
            let planet = CGPoint(
                x: geo.size.width / 2 + x * cos(r) - y * sin(r),
                y: geo.size.height / 2 + x * sin(r) + y * cos(r)
            )
            // The gradient measures angles from the centre, not along the
            // ellipse, so the trail ends at the planet's polar angle.
            let polar = Angle.radians(atan2(y, x))
            ZStack {
                Ellipse()
                    .stroke(
                        AngularGradient(
                            colors: [color.opacity(0), color.opacity(0.5), color],
                            center: .center,
                            startAngle: polar - .degrees(360),
                            endAngle: polar
                        ),
                        lineWidth: 1
                    )
                    .frame(width: a * 2, height: b * 2)
                    .rotationEffect(Self.tilt)
                Circle()
                    .fill(Theme.ember)
                    .frame(width: 9, height: 9)
                    .background(Circle().fill(Theme.ember.opacity(0.25)).frame(width: 20, height: 20).blur(radius: 4))
                    .position(planet)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Buttons

/// Press feedback for a pill button: it dips.
struct BrutButtonStyle: ButtonStyle {
    enum Kind {
        /// Bone pill, ink text, an arrow. One per screen: the way forward.
        case primary
        /// Lime pill, ink text, an arrow. The thing to tap right now.
        case accent
        /// Outlined pill, bone text.
        case secondary
        /// Bone text on nothing. "Cancel", "Sign out", a link.
        case quiet
    }

    var kind: Kind = .primary
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        HStack(spacing: 10) {
            configuration.label
            if kind == .primary || kind == .accent {
                Image(systemName: "arrow.right")
                    .font(.scaled(size: 13, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        .font(.scaled(size: kind == .quiet ? 14 : 16, weight: .semibold))
        .foregroundStyle(textColor)
        .padding(.horizontal, kind == .quiet ? 4 : 22)
        .frame(maxWidth: fullWidth ? .infinity : nil)
        .frame(minHeight: kind == .quiet ? 36 : 54)
        .background {
            if kind != .quiet {
                Capsule().fill(fill)
                Capsule().strokeBorder(kind == .secondary ? Theme.line : .clear, lineWidth: Theme.lineWidth)
            }
        }
        .contentShape(Capsule())
        .scaleEffect(pressed ? 0.98 : 1)
        .opacity(pressed ? 0.82 : 1)
        .animation(Theme.snap, value: pressed)
    }

    private var fill: Color {
        switch kind {
        case .primary: Theme.fg
        case .accent: Theme.accent
        case .secondary: Theme.fg.opacity(0.04)
        case .quiet: .clear
        }
    }

    private var textColor: Color {
        switch kind {
        case .primary, .accent: Theme.ink
        case .secondary, .quiet: Theme.fg
        }
    }
}

/// The main action on a screen.
struct SancharaPrimaryButton: View {
    let title: String
    var isLoading = false
    var kind: BrutButtonStyle.Kind = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title)
                    .multilineTextAlignment(.center)
                    .opacity(isLoading ? 0 : 1)
                if isLoading {
                    ProgressView().tint(kind == .secondary || kind == .quiet ? Theme.fg : Theme.ink)
                }
            }
        }
        .buttonStyle(BrutButtonStyle(kind: kind))
        .disabled(isLoading)
    }
}

/// A lesser action beside a primary one.
struct SancharaSecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(BrutButtonStyle(kind: .secondary))
    }
}

/// A round control with one symbol: the arrow that submits, the cross that
/// closes, the toolbar's buttons.
struct CircleButton: View {
    enum Fill { case accent, bone, outline }

    let systemImage: String
    let label: String
    var fill: Fill = .outline
    var size: CGFloat = 44
    var badge: Int = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.scaled(size: size * 0.36, weight: .semibold))
                .foregroundStyle(fill == .outline ? Theme.fg : Theme.ink)
                .frame(width: size, height: size)
                .background {
                    switch fill {
                    case .accent: Circle().fill(Theme.accent)
                    case .bone: Circle().fill(Theme.fg)
                    case .outline:
                        Circle().fill(Theme.fg.opacity(0.04))
                        Circle().strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text(badge > 9 ? "9+" : "\(badge)")
                            .font(.scaled(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Capsule().fill(Theme.accent))
                            .overlay(Capsule().stroke(Theme.bg, lineWidth: 2))
                            .offset(x: 4, y: -4)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(DipButtonStyle())
        .accessibilityLabel(badge > 0 ? L10n.string("\(label), \(badge) unread") : label)
    }
}

/// The toolbar's buttons. A `CircleButton` under the name the screens use.
struct BrutIconButton: View {
    let systemImage: String
    let label: String
    var tint: Color = Theme.fg
    var badge: Int = 0
    let action: () -> Void

    var body: some View {
        CircleButton(systemImage: systemImage, label: label, fill: .outline, size: 38, badge: badge, action: action)
    }
}

/// Press feedback for anything that is not a pill: a small dip.
struct DipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(Theme.snap, value: configuration.isPressed)
    }
}

// MARK: - Chips and tags

/// A tappable option — a suggested question, a mode.
struct BrutChip: View {
    let text: String
    var active = false
    var color: Color = Theme.fg
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.scaled(size: 13, weight: .medium))
                .foregroundStyle(active ? Theme.ink : Theme.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background {
                    Capsule().fill(active ? color : Theme.fg.opacity(0.04))
                    Capsule().strokeBorder(active ? color : Theme.line, lineWidth: Theme.lineWidth)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(DipButtonStyle())
    }
}

/// A small uppercase label on a flat fill: NOW, MORNING, WARNING.
struct BrutTag: View {
    let text: String
    var fill: Color = Theme.accent
    var textColor: Color = Theme.ink
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Text(text)
            .font(.scaled(size: 10, weight: .bold))
            .textCase(.uppercase)
            .tracking(0.8)
            // A tag is one word or two; at the accessibility sizes, in a tight
            // row, it shrinks a little rather than breaking "MORNING" across
            // lines. Ordinary sizes keep the plain layout.
            .lineLimit(typeSize.isAccessibilitySize ? 1 : nil)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 0.6 : 1)
            .foregroundStyle(textColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(fill))
    }
}

/// A numbered pill: "01." beside a step or a section.
struct NumberBadge: View {
    let number: Int
    var fill: Color = Theme.fg

    var body: some View {
        Text(String(format: "%02d.", number))
            .font(.scaled(size: 17, weight: .semibold).monospacedDigit())
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
            .accessibilityLabel("Step \(number)")
    }
}

// MARK: - Form controls

/// A form field: text over a single line, which brightens when the field has
/// focus. `label` sits above it in the eyebrow style when given.
struct SancharaField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure = false
    var keyboard: UIKeyboardType = .default
    var textContentType: UITextContentType?
    var label: String?

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { Text(label).eyebrow() }
            Group {
                if isSecure {
                    SecureField("", text: $text, prompt: prompt)
                } else {
                    TextField("", text: $text, prompt: prompt)
                }
            }
            .font(.scaled(size: 17))
            .foregroundStyle(Theme.fg)
            .keyboardType(keyboard)
            .textContentType(textContentType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($isFocused)
            .padding(.vertical, 10)

            Rectangle()
                .fill(isFocused ? Theme.accent : Theme.line)
                .frame(height: isFocused ? 2 : 1)
                .animation(Theme.snap, value: isFocused)
        }
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(Theme.muted.opacity(0.8))
    }
}

/// A password field with a reveal toggle — choosing a password you cannot see
/// is the most common reason a sign-up attempt fails twice.
struct SancharaSecureField: View {
    let placeholder: String
    @Binding var text: String
    var textContentType: UITextContentType? = .password
    var label: String?

    @State private var isRevealed = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { Text(label).eyebrow() }
            HStack(spacing: 8) {
                Group {
                    if isRevealed {
                        TextField("", text: $text, prompt: prompt)
                    } else {
                        SecureField("", text: $text, prompt: prompt)
                    }
                }
                .font(.scaled(size: 17))
                .foregroundStyle(Theme.fg)
                .textContentType(textContentType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($isFocused)

                Button {
                    isRevealed.toggle()
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.scaled(size: 15, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 32, height: 32)
                        .padding(6).contentShape(Rectangle()).padding(-6)
                }
                .accessibilityLabel(isRevealed ? L10n.string("Hide password") : L10n.string("Show password"))
            }
            .padding(.vertical, 4)

            Rectangle()
                .fill(isFocused ? Theme.accent : Theme.line)
                .frame(height: isFocused ? 2 : 1)
                .animation(Theme.snap, value: isFocused)
        }
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(Theme.muted.opacity(0.8))
    }
}

/// Two to four options as words on a line, the chosen one underlined.
struct BrutSegmented<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selection: Option
    var activeFill: Color = Theme.accent
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let active = option.0 == selection
                Button {
                    withAnimation(Theme.snap) { selection = option.0 }
                } label: {
                    VStack(spacing: 10) {
                        Text(option.1)
                            .font(.scaled(size: 14, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? Theme.fg : Theme.muted)
                            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.8)
                        Rectangle()
                            .fill(active ? activeFill : .clear)
                            .frame(height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.rule).frame(height: 1)
        }
    }
}

/// A thin progress line with a marker where it has got to.
struct BrutProgressBar: View {
    let progress: Double
    var tint: Color = Theme.accent
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            let clamped = CGFloat(max(0, min(1, progress)))
            let width: CGFloat = clamped * geo.size.width
            let knob: CGFloat = height + 8
            let knobX: CGFloat = max(0, min(width - knob / 2, geo.size.width - knob))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.rule).frame(height: height)
                Capsule().fill(tint).frame(width: max(width, height), height: height)
                Circle()
                    .fill(Theme.bg)
                    .overlay(Circle().stroke(tint, lineWidth: 2))
                    .frame(width: knob, height: knob)
                    .offset(x: knobX)
            }
            .frame(height: knob)
        }
        .frame(height: height + 8)
    }
}

// MARK: - Data

/// A small label on the left, a large value on the right, a rule beneath.
/// The row a fact is shown in: "Mahadasha … Venus", "Lagna … Vrishchika".
struct DataRow: View {
    let label: String
    let value: String
    /// A small note under the value: a date, a degree, a caption.
    var detail: String?
    var valueSize: CGFloat = 26
    var valueColor: Color = Theme.fg
    var showsRule = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(label)
                    .font(.scaled(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(value)
                        .font(.brutDisplay(valueSize))
                        .tracking(-valueSize * 0.03)
                        .foregroundStyle(valueColor)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if let detail {
                        Text(detail)
                            .font(.brutMono(11))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .padding(.vertical, 16)
            if showsRule { BrutDivider() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(detail.map { "\(label), \(value), \($0)" } ?? "\(label), \(value)")
    }
}

// MARK: - Screen furniture

/// The top of every screen: a small label, one large phrase, and a sentence
/// saying what the screen is for.
///
/// The sentence is not decoration. People were opening the app and not
/// knowing what any of it was for; this is the screen explaining itself
/// before anything is tapped.
struct ScreenHeader: View {
    let eyebrow: String
    let title: String
    let blurb: String
    var accent: Color = Theme.accent
    var titleSize: CGFloat = 40
    /// Ends the title with a diagonal arrow in the accent — "this way in".
    var trailingArrow: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(eyebrow)
                    .font(.scaled(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
            }
            (trailingArrow ? Text(title).headlineArrow(accent) : Text(title))
                .brutHeading(titleSize)
                .fixedSize(horizontal: false, vertical: true)
            Text(blurb)
                .font(.brutBody(15))
                .foregroundStyle(Theme.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        // Spelled out so VoiceOver never reads the arrow glyph aloud.
        .accessibilityLabel("\(eyebrow). \(title). \(blurb)")
        .accessibilityAddTraits(.isHeader)
    }
}

/// Nothing here yet: an outlined card with an orbit, saying what will appear.
struct BrutEmptyState: View {
    let title: String
    let message: String
    /// `nil` shows the Astra mark.
    var systemImage: String? = nil
    /// A drawn sky mark, shown in place of either.
    var mark: SkyBody? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let mark {
                SkyMark(mark, size: 30)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .font(.scaled(size: 20, weight: .medium))
                    .foregroundStyle(Theme.accent)
            } else {
                AstraMark(size: 20, glow: false)
            }
            Text(title)
                .font(.brutTitle(20))
                .foregroundStyle(Theme.fg)
            Text(message)
                .font(.brutBody(14))
                .foregroundStyle(Theme.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            OrbitDecoration(color: Theme.fg.opacity(0.22))
                .frame(width: 96, height: 96)
                .offset(x: 4, y: -12)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .brutCard()
    }
}

/// An inline notice: an error, or a confirmation.
struct BrutNotice: View {
    enum Tone { case error, info }
    let text: String
    var tone: Tone = .error

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: tone == .error ? "exclamationmark.circle.fill" : "info.circle.fill")
                .font(.scaled(size: 14))
                .foregroundStyle(tone == .error ? Theme.ember : Theme.accent)
            Text(text)
                .font(.scaled(size: 14, weight: .medium))
                .foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutBordered(
            fill: (tone == .error ? Theme.ember : Theme.accent).opacity(0.10),
            line: (tone == .error ? Theme.ember : Theme.accent).opacity(0.55)
        )
    }
}

// MARK: - Figures and tables

/// An oversized figure with its unit set small beside it on the same
/// baseline — "38 %", "05 October", "6.4 years" — and an optional caption
/// beneath. Light weight and tabular digits: the size does the shouting.
///
/// The figure grows with Dynamic Type, but only so far: past half again its
/// design size a numeral stops being a figure and starts being a wall.
struct BigNumber: View {
    let value: String
    var unit: String? = nil
    var caption: String? = nil
    var size: CGFloat = 64
    var color: Color = Theme.fg
    var unitColor: Color = Theme.muted

    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    init(
        value: String,
        unit: String? = nil,
        caption: String? = nil,
        size: CGFloat = 64,
        color: Color = Theme.fg,
        unitColor: Color = Theme.muted
    ) {
        self.value = value
        self.unit = unit
        self.caption = caption
        self.size = size
        self.color = color
        self.unitColor = unitColor
    }

    private var figureSize: CGFloat { size * min(scale, 1.5) }
    private var unitSize: CGFloat { max(13, figureSize * 0.24) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .lastTextBaseline, spacing: figureSize * 0.08) {
                Text(value)
                    .font(.brutNumeral(figureSize))
                    .tracking(-figureSize * 0.04)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let unit, !unit.isEmpty {
                    Text(unit)
                        .font(.scaled(size: unitSize, weight: .medium))
                        .foregroundStyle(unitColor)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if let caption, !caption.isEmpty {
                Text(caption)
                    .font(.scaled(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(value: value, unit: unit, caption: caption))
    }

    /// "38 percent", "6.4 years, until 2031".
    static func spoken(value: String, unit: String?, caption: String? = nil) -> String {
        var text = value
        if let unit, !unit.isEmpty { text += " " + spokenUnit(unit) }
        if let caption, !caption.isEmpty { text += ", " + caption }
        return text
    }

    static func spokenUnit(_ unit: String) -> String {
        switch unit.trimmingCharacters(in: .whitespaces) {
        case "%": L10n.string("percent")
        case "yrs", "y": L10n.string("years")
        case "°": L10n.string("degrees")
        default: unit
        }
    }
}

/// A small label with a tiny circled icon on the left, a big figure on the
/// right, and a hairline under both: "Progress ··· 38 %".
struct StatRow: View {
    let label: String
    var systemImage: String? = nil
    let value: String
    var unit: String? = nil
    /// A note under the figure: "until March 2031".
    var caption: String? = nil
    var valueSize: CGFloat = 52
    var valueColor: Color = Theme.fg
    var showsRule = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                HStack(spacing: 8) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.scaled(size: 9, weight: .bold))
                            .foregroundStyle(Theme.fg)
                            .frame(width: 20, height: 20)
                            .overlay(Circle().strokeBorder(Theme.line, lineWidth: Theme.lineWidth))
                    }
                    Text(label)
                        .font(.scaled(size: 13, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                BigNumber(value: value, unit: unit, size: valueSize, color: valueColor)
            }
            .padding(.top, 12)
            .padding(.bottom, caption == nil ? 12 : 4)
            if let caption, !caption.isEmpty {
                Text(caption)
                    .font(.brutMono(11))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.bottom, 12)
            }
            if showsRule { BrutDivider() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(BigNumber.spoken(value: value, unit: unit, caption: caption))")
    }
}

/// The foot of a card or a screen: a numbered bone pill on the left, what
/// tapping does and a round arrow on the right. The whole row is the button.
struct StepFooter: View {
    let step: Int
    let label: String
    var fill: CircleButton.Fill = .accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(String(format: "%02d.", step))
                    .font(.scaled(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.fg))
                Spacer(minLength: 8)
                Text(label)
                    .font(.scaled(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.fg)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "arrow.up.right")
                    .font(.scaled(size: 16, weight: .semibold))
                    .foregroundStyle(fill == .outline ? Theme.fg : Theme.ink)
                    .frame(width: 44, height: 44)
                    .background {
                        switch fill {
                        case .accent: Circle().fill(Theme.accent)
                        case .bone: Circle().fill(Theme.fg)
                        case .outline: Circle().strokeBorder(Theme.line, lineWidth: Theme.lineWidth)
                        }
                    }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle())
        .accessibilityLabel(label)
        .accessibilityHint("Step \(step)")
    }
}

/// A full-width link between two hairlines: "WHY THIS PERIOD MATTERS →".
/// For the secondary way on from a section — never the main action.
struct ViewMoreRow: View {
    let title: String
    var systemImage: String = "arrow.right"
    var isLoading = false
    /// Off when the row sits directly under another one, so the hairlines
    /// do not double up.
    var showsTopRule = true
    var tint: Color = Theme.fg
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                if showsTopRule { BrutDivider() }
                HStack(spacing: 12) {
                    Text(title)
                        .font(.scaled(size: 12, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(1.3)
                        .foregroundStyle(tint)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Group {
                        if isLoading {
                            ProgressView().tint(tint)
                        } else {
                            Image(systemName: systemImage)
                                .font(.scaled(size: 13, weight: .semibold))
                                .foregroundStyle(tint)
                        }
                    }
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                }
                .padding(.vertical, 14)
                .frame(minHeight: 52)
                BrutDivider()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(DipButtonStyle())
        .disabled(isLoading)
        .accessibilityLabel(title)
    }
}

/// The inverted band over a table: bone bar, ink text, the columns named.
struct TableBand: View {
    let leading: String
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            Text(leading)
            Spacer(minLength: 8)
            if let trailing { Text(trailing) }
        }
        .font(.scaled(size: 11, weight: .bold))
        .textCase(.uppercase)
        .tracking(1.2)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 32)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.fg))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trailing.map { "\(leading), \($0)" } ?? leading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One row of a two-column hairline table: label left, value right.
struct TableRow: View {
    let label: String
    let value: String
    var detail: String? = nil
    var showsRule = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label)
                    .font(.scaled(size: 15, weight: .regular))
                    .foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(value)
                        .font(.brutMono(13))
                        .foregroundStyle(Theme.fg)
                        .multilineTextAlignment(.trailing)
                    if let detail {
                        Text(detail)
                            .font(.brutMono(11, weight: .regular))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            if showsRule { BrutDivider() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(detail.map { "\(label), \(value), \($0)" } ?? "\(label), \(value)")
    }
}

/// A horizontal run of uppercase labels — months, years, periods — the
/// chosen one bold with a short bar above it. Scrolls itself so the choice
/// is always in view.
struct MonthScrubber<ID: Hashable>: View {
    let items: [(id: ID, label: String)]
    @Binding var selection: ID
    var tint: Color = Theme.accent
    /// What VoiceOver calls the whole strip.
    var accessibilityName: String = L10n.string("Periods")

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        let active = item.id == selection
                        Button {
                            withAnimation(Theme.snap) { selection = item.id }
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Rectangle()
                                    .fill(active ? tint : .clear)
                                    .frame(width: 18, height: 2)
                                Text(item.label)
                                    .font(.scaled(size: 12, weight: active ? .bold : .regular))
                                    .textCase(.uppercase)
                                    .tracking(1.1)
                                    .foregroundStyle(active ? Theme.fg : Theme.muted)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(item.id)
                        .accessibilityLabel(item.label)
                        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(.horizontal, 2)
            }
            .onAppear { proxy.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) { _, chosen in
                withAnimation(Theme.ease) { proxy.scrollTo(chosen, anchor: .center) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityName)
    }
}

// MARK: - Readable width

extension View {
    /// Caps content at `width` and centres it. On a phone the cap is wider
    /// than the screen, so nothing changes; on an iPad it keeps lines and
    /// cards at a readable measure instead of stretching edge to edge.
    func readableColumn(_ width: CGFloat) -> some View {
        frame(maxWidth: width)
            .frame(maxWidth: .infinity)
    }
}
