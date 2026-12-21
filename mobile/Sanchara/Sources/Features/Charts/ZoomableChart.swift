import SwiftUI

/// The arithmetic of zooming a square chart: how far it may scale, and how far
/// it may be dragged before an edge of the chart leaves the frame.
struct ZoomState: Equatable {
    static let maxScale: CGFloat = 3

    private(set) var scale: CGFloat = 1
    private(set) var offset: CGSize = .zero

    /// Sets the scale, held between 1 and `maxScale`, and re-clamps the offset to it.
    mutating func pinch(to scale: CGFloat, side: CGFloat) {
        self.scale = min(max(scale, 1), Self.maxScale)
        offset = Self.clamped(offset, scale: self.scale, side: side)
    }

    /// Moves the chart by `translation`. Nothing moves at scale 1.
    mutating func drag(by translation: CGSize, side: CGFloat) {
        offset = Self.clamped(
            CGSize(width: offset.width + translation.width, height: offset.height + translation.height),
            scale: scale, side: side
        )
    }

    /// Double-tap: out to 2, or back to 1 from anywhere above 1.
    mutating func toggle(side: CGFloat) {
        pinch(to: scale > 1 ? 1 : 2, side: side)
    }

    /// Re-clamps the offset after the chart's side changes (rotation, resize).
    mutating func fit(side: CGFloat) {
        pinch(to: scale, side: side)
    }

    /// At scale `s` the chart is `side * s` wide in a frame `side` wide, so it
    /// can slide `side * (s - 1) / 2` either way.
    private static func clamped(_ offset: CGSize, scale: CGFloat, side: CGFloat) -> CGSize {
        let limit = max(0, side * (scale - 1) / 2)
        return CGSize(
            width: min(max(offset.width, -limit), limit),
            height: min(max(offset.height, -limit), limit)
        )
    }
}

/// A chart's zoom, as the chart inside it can see it: whether it is zoomed,
/// and a way back to rest.
@Observable @MainActor
final class ZoomControl {
    var state = ZoomState()

    /// Back to scale 1 with the app's easing (at once under Reduce Motion).
    /// Returns how long that takes: 0 when it was at rest already.
    @discardableResult
    func resetToRest() -> Double {
        guard state.scale > 1 || state.offset != .zero else { return 0 }
        guard let ease = Theme.ease else {
            state.pinch(to: 1, side: 0)
            return 0
        }
        withAnimation(ease) { state.pinch(to: 1, side: 0) }
        return 0.6
    }
}

extension EnvironmentValues {
    /// The zoom of the chart this view is drawn in, if it is zoomable.
    @Entry var chartZoom: ZoomControl? = nil
}

/// A chart that can be pinched, panned and double-tapped, with a button that
/// opens it full screen. `content` is told whether it is the full-screen copy.
struct ZoomableChart<Content: View>: View {
    let title: String
    /// When this changes, the chart comes back to rest: a new chart starts unzoomed.
    var resetsOn: AnyHashable? = nil
    let content: (_ fullScreen: Bool) -> Content

    @State private var showsFullScreen = false

    init(title: String, resetsOn: AnyHashable? = nil, @ViewBuilder content: @escaping (_ fullScreen: Bool) -> Content) {
        self.title = title
        self.resetsOn = resetsOn
        self.content = content
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            ZoomArea(doubleTapZooms: false, resetsOn: resetsOn) { content(false) }
                .aspectRatio(1, contentMode: .fit)
            // Under the square, not over it: it never covers a house and does
            // not move or scale with the zoom.
            CircleButton(
                systemImage: "arrow.up.left.and.arrow.down.right",
                label: L10n.string("Open chart full screen"),
                size: 38
            ) { showsFullScreen = true }
        }
        .fullScreenCover(isPresented: $showsFullScreen) {
            FullScreenChart(title: title) { content(true) }
        }
    }
}

/// The square that does the zooming. Pinch is a simultaneous gesture, so a tap
/// on a house still reaches the chart at once, and it needs two fingers, so it
/// never competes with the page's scroll. The pan exists only above scale 1, so
/// at scale 1 a finger starting on the chart scrolls the page as if the chart
/// were not there.
///
/// Double-tap zooms only where `doubleTapZooms` is set (the full-screen view):
/// it is high priority there, so a house's single tap waits for it to fail.
/// Inline, houses stay instant and there is no double-tap.
private struct ZoomArea<Content: View>: View {
    let doubleTapZooms: Bool
    var resetsOn: AnyHashable? = nil
    @ViewBuilder let content: () -> Content

    @State private var control = ZoomControl()
    private var zoom: ZoomState {
        get { control.state }
        nonmutating set { control.state = newValue }
    }
    // Gesture state resets itself when a gesture is cancelled or switched off,
    // where onEnded would never run. nil means "no gesture seen yet".
    @GestureState private var pinchStart: CGFloat?
    @GestureState private var panStart: CGSize?

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            content()
                .environment(\.chartZoom, control)
                .frame(width: side, height: side)
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
                .frame(width: side, height: side)
                .clipped()
                .contentShape(Rectangle())
                .frame(width: proxy.size.width, height: proxy.size.height)
                .gesture(pan(side: side), including: zoom.scale > 1 ? .all : .subviews)
                .simultaneousGesture(pinch(side: side))
                .doubleTapGesture(enabled: doubleTapZooms) {
                    if Theme.reducesMotion {
                        zoom.toggle(side: side)
                    } else {
                        withAnimation(.spring(duration: 0.3)) { zoom.toggle(side: side) }
                    }
                }
                .onChange(of: side) { zoom.fit(side: side) }
                .onChange(of: resetsOn) { control.resetToRest() }
        }
    }

    private func pinch(side: CGFloat) -> some Gesture {
        MagnifyGesture()
            .updating($pinchStart) { _, start, _ in
                if start == nil { start = zoom.scale }
            }
            .onChanged { value in
                // Skipped until the start is recorded, so the order the two
                // callbacks run in does not matter.
                guard let start = pinchStart else { return }
                zoom.pinch(to: start * value.magnification, side: side)
            }
    }

    private func pan(side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($panStart) { _, start, _ in
                if start == nil { start = zoom.offset }
            }
            .onChanged { value in
                guard let start = panStart else { return }
                let target = CGSize(
                    width: start.width + value.translation.width,
                    height: start.height + value.translation.height
                )
                zoom.drag(
                    by: CGSize(width: target.width - zoom.offset.width, height: target.height - zoom.offset.height),
                    side: side
                )
            }
    }
}

private extension View {
    /// Attaches the double-tap only when `enabled`. Where it is not, the view is
    /// returned as it was, with no gesture mask that could switch off the
    /// taps of the views inside it.
    @ViewBuilder
    func doubleTapGesture(enabled: Bool, perform action: @escaping () -> Void) -> some View {
        if enabled {
            highPriorityGesture(TapGesture(count: 2).onEnded(action))
        } else {
            self
        }
    }
}

/// The chart on `Theme.bg`, as large as the screen allows, with its own zoom.
private struct FullScreenChart<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(verbatim: title)
                    .font(.scaled(size: 17, weight: .bold))
                    .foregroundStyle(Theme.fg)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }
                    .font(.scaled(size: 14, weight: .bold))
                    .foregroundStyle(Theme.fg)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            ZoomArea(doubleTapZooms: true, content: content)
        }
        .background(Theme.bg.ignoresSafeArea())
    }
}
