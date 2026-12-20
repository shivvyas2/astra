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

/// A chart that can be pinched, panned and double-tapped, with a button that
/// opens it full screen. `content` is told whether it is the full-screen copy.
struct ZoomableChart<Content: View>: View {
    let title: String
    let content: (_ fullScreen: Bool) -> Content

    @State private var showsFullScreen = false

    init(title: String, @ViewBuilder content: @escaping (_ fullScreen: Bool) -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        ZoomArea { content(false) }
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .topTrailing) {
                CircleButton(
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    label: L10n.string("Open chart full screen"),
                    size: 38
                ) { showsFullScreen = true }
                .padding(8)
            }
            .fullScreenCover(isPresented: $showsFullScreen) {
                FullScreenChart(title: title) { content(true) }
            }
    }
}

/// The square that does the zooming. Pinch and double-tap are simultaneous
/// gestures, so a tap on a house still reaches the chart, and neither claims a
/// one-finger drag. The pan exists only above scale 1, so at scale 1 a finger
/// starting on the chart scrolls the page as if the chart were not there.
private struct ZoomArea<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @State private var zoom = ZoomState()
    @State private var pinchStart: CGFloat?
    @State private var lastTranslation: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            content()
                .frame(width: side, height: side)
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
                .frame(width: side, height: side)
                .clipped()
                .contentShape(Rectangle())
                .frame(width: proxy.size.width, height: proxy.size.height)
                .gesture(pan(side: side), including: zoom.scale > 1 ? .all : .subviews)
                .simultaneousGesture(pinch(side: side))
                .simultaneousGesture(
                    TapGesture(count: 2).onEnded {
                        if Theme.reducesMotion {
                            zoom.toggle(side: side)
                        } else {
                            withAnimation(.spring(duration: 0.3)) { zoom.toggle(side: side) }
                        }
                    }
                )
        }
    }

    private func pinch(side: CGFloat) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? zoom.scale
                pinchStart = start
                zoom.pinch(to: start * value.magnification, side: side)
            }
            .onEnded { _ in pinchStart = nil }
    }

    private func pan(side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                let step = CGSize(
                    width: value.translation.width - lastTranslation.width,
                    height: value.translation.height - lastTranslation.height
                )
                lastTranslation = value.translation
                zoom.drag(by: step, side: side)
            }
            .onEnded { _ in lastTranslation = .zero }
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
            ZoomArea(content: content)
        }
        .background(Theme.bg.ignoresSafeArea())
    }
}
