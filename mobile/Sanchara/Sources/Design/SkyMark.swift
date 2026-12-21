import SwiftUI

/// The nine grahas as drawn marks.
enum SkyBody: String, CaseIterable {
    case sun, moon, mars, mercury, jupiter, venus, saturn, rahu, ketu

    /// A graha by the API's English name ("Sun"); nil for anything else.
    init?(planet: String) {
        self.init(rawValue: planet.lowercased())
    }
}

/// The sky in a seventies-poster style: thick outlines, flat fills, a sun cut
/// by stripes, a moon with crater dots. Drawn on a 100 by 100 grid and scaled,
/// so one drawing is sharp from a tab title down to a table row. Decoration:
/// the name beside it is what VoiceOver reads.
struct SkyMark: View {
    let kind: SkyBody
    var size: CGFloat = 24

    init(_ kind: SkyBody, size: CGFloat = 24) {
        self.kind = kind
        self.size = size
    }

    var body: some View {
        Canvas { context, canvas in
            let scale = min(canvas.width, canvas.height) / 100
            context.scaleBy(x: scale, y: scale)
            Self.draw(kind, in: context)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: - Drawing

    private static let line = Theme.fg
    private static let ink = Theme.ink
    private static let outline: CGFloat = 6

    private static func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    /// Horizontal bands across `shape`, kept inside it.
    private static func stripes(_ ys: [CGFloat], width: CGFloat, across shape: Path, in context: GraphicsContext) {
        var bands = Path()
        for y in ys {
            bands.move(to: CGPoint(x: 0, y: y))
            bands.addLine(to: CGPoint(x: 100, y: y))
        }
        context.drawLayer { layer in
            layer.clip(to: shape)
            layer.stroke(bands, with: .color(ink), lineWidth: width)
        }
    }

    private static func outlined(_ shape: Path, fill: Color, in context: GraphicsContext) {
        context.fill(shape, with: .color(fill))
        context.stroke(shape, with: .color(line), lineWidth: outline)
    }

    static func draw(_ kind: SkyBody, in context: GraphicsContext) {
        switch kind {
        case .sun:
            var rays = Path()
            for step in 0..<8 {
                let angle = Double(step) * .pi / 4
                rays.move(to: CGPoint(x: 50 + 40 * cos(angle), y: 50 + 40 * sin(angle)))
                rays.addLine(to: CGPoint(x: 50 + 48 * cos(angle), y: 50 + 48 * sin(angle)))
            }
            context.stroke(rays, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            let face = disc(50, 50, 28)
            context.fill(face, with: .color(Theme.accent))
            stripes([54, 64], width: 5, across: face, in: context)
            context.stroke(face, with: .color(line), lineWidth: outline)

        case .moon:
            let crescent = disc(50, 50, 40).subtracting(disc(70, 36, 32))
            context.fill(crescent, with: .color(Theme.fg))
            for (x, y) in [(28.0, 48.0), (30.0, 66.0), (46.0, 80.0)] {
                context.fill(disc(x, y, 4), with: .color(ink))
            }

        case .mars:
            let face = disc(50, 50, 30)
            context.fill(face, with: .color(Theme.ember))
            stripes([50], width: 6, across: face, in: context)
            context.stroke(face, with: .color(line), lineWidth: outline)

        case .mercury:
            outlined(disc(50, 50, 22), fill: Theme.violet, in: context)

        case .jupiter:
            let face = disc(50, 50, 32)
            context.fill(face, with: .color(Theme.accent))
            stripes([42, 58], width: 5, across: face, in: context)
            context.stroke(face, with: .color(line), lineWidth: outline)

        case .venus:
            context.fill(disc(50, 50, 30), with: .color(Theme.fg))
            context.fill(disc(50, 50, 9), with: .color(Theme.ember))

        case .saturn:
            // The ring passes behind the planet: draw the planet, the ring,
            // then the planet's top half again over the ring.
            let face = disc(50, 50, 24)
            let ring = Path(ellipseIn: CGRect(x: 6, y: 40, width: 88, height: 22))
            context.fill(face, with: .color(Theme.violet))
            context.stroke(ring, with: .color(line), lineWidth: outline)
            context.drawLayer { layer in
                layer.clip(to: Path(CGRect(x: 0, y: 0, width: 100, height: 50)))
                layer.fill(face, with: .color(Theme.violet))
            }

        case .rahu:
            outlined(disc(50, 50, 30), fill: ink, in: context)
            context.fill(disc(62, 40, 8), with: .color(Theme.ember))

        case .ketu:
            // A comet: a head with three streaks trailing down and left.
            var streaks = Path()
            for (start, end) in [((48.0, 46.0), (14.0, 80.0)), ((56.0, 58.0), (30.0, 88.0)), ((40.0, 38.0), (12.0, 58.0))] {
                streaks.move(to: CGPoint(x: start.0, y: start.1))
                streaks.addLine(to: CGPoint(x: end.0, y: end.1))
            }
            context.stroke(streaks, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            outlined(disc(62, 36, 20), fill: Theme.ember, in: context)
        }
    }
}

/// A tab's one title: a sky mark and a bold word. What the screen is for sits
/// behind the info button, there when wanted instead of on every visit.
struct TabTitle<Trailing: View>: View {
    let title: String
    let mark: SkyBody
    var info: String?
    var size: CGFloat = 40
    @ViewBuilder var trailing: () -> Trailing

    @State private var showsInfo = false

    init(_ title: String, mark: SkyBody, info: String? = nil, size: CGFloat = 40,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.mark = mark
        self.info = info
        self.size = size
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SkyMark(mark, size: size * 1.05)
            Text(title)
                .brutHeading(size)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            if let info {
                Button { showsInfo = true } label: {
                    Image(systemName: "info.circle")
                        .font(.scaled(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L10n.string("About \(title)"))
                .popover(isPresented: $showsInfo) {
                    Text(info)
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.fg)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 280, alignment: .leading)
                        .padding(20)
                        .presentationCompactAdaptation(.popover)
                        .presentationBackground(Theme.surfaceRaised)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension TabTitle where Trailing == EmptyView {
    init(_ title: String, mark: SkyBody, info: String? = nil, size: CGFloat = 40) {
        self.init(title, mark: mark, info: info, size: size) { EmptyView() }
    }
}
