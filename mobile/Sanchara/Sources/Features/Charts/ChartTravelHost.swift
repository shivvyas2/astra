// The host that plays a travel over a diamond chart.
import SwiftUI
import UIKit

extension EnvironmentValues {
    /// While planets travel over a chart, its own labels (planets and sign
    /// numbers) are not drawn. They keep their places, so nothing else on the
    /// chart moves.
    @Entry var chartLabelsHidden = false
}

private struct KeyedFrames: Equatable {
    let key: String
    let frames: ChartFrames
}

/// Seen label places, by chart, so a travel can leave from where the chart
/// being left really stood.
private final class ChartFramesSeen {
    private var byKey: [String: ChartFrames] = [:]
    private var order: [String] = []

    func keep(_ frames: ChartFrames, for key: String) {
        guard !frames.rects.isEmpty else { return }
        if byKey[key] == nil { order.append(key) }
        byKey[key] = frames
        while order.count > 4 { byKey[order.removeFirst()] = nil }
    }

    func frames(for key: String) -> ChartFrames? { byKey[key] }
}

extension View {
    /// The chart with its labels hidden and one frame of `leg` drawn over it,
    /// at `t` seconds, as the travel host lays them. For pictures and tests.
    func travelFrame(_ leg: ChartLeg, at t: Double, glyphSize: CGFloat, numeralSize: CGFloat) -> some View {
        environment(\.chartLabelsHidden, true)
            .overlayPreferenceValue(ChartLabelAnchors.self) { anchors in
                GeometryReader { proxy in
                    let frames = ChartFrames(size: proxy.size, rects: anchors.mapValues { proxy[$0] })
                    Canvas { context, size in
                        ChartTravel.draw(leg, destination: frames, glyphSize: glyphSize, numeralSize: numeralSize, in: context, size: size, at: t)
                    }
                }
            }
    }
}

/// A diamond chart that plays the travel when the person switches the chart
/// it shows, or, given `from`, when it first appears. At rest it is `content`
/// and nothing else.
struct ChartTravelHost<Content: View>: View {
    let target: ChartStop
    /// Played from when the chart first appears: a pushed screen's birth
    /// chart, or the chart a step left.
    var from: ChartStop? = nil
    /// How long a first-appear travel waits: a push's length, or nothing.
    var appearDelay: Double = 0
    /// Counts the person's own switches. A new chart with no new switch (one
    /// that loaded, or another person's) is not a travel.
    var switches: Int = 0
    /// False where the chart is about to draw itself for the first time.
    var enabled = true
    let script: NameScript
    @ViewBuilder let content: () -> Content

    @State private var leg: ChartLeg?
    @State private var start: Date?
    /// The chart last settled on, which the next travel leaves.
    @State private var last: ChartStop?
    @State private var lastSwitches: Int
    @State private var run: Task<Void, Never>?
    @State private var seen = ChartFramesSeen()
    @Environment(\.pageIsShowing) private var pageIsShowing
    @Environment(\.chartZoom) private var zoom
    @ScaledMetric(relativeTo: .footnote) private var glyphSize: CGFloat = 15
    @ScaledMetric(relativeTo: .caption2) private var numeralSize: CGFloat = 11

    init(target: ChartStop, from: ChartStop? = nil, appearDelay: Double = 0, switches: Int = 0, enabled: Bool = true,
         script: NameScript, @ViewBuilder content: @escaping () -> Content) {
        self.target = target
        self.from = from
        self.appearDelay = appearDelay
        self.switches = switches
        self.enabled = enabled
        self.script = script
        self.content = content
        _lastSwitches = State(initialValue: switches)
    }

    /// Hidden from the update a new chart arrives in, before the travel is
    /// set going, so its labels never flash in their new places. The same
    /// rule as the travel itself.
    private var hidesLabels: Bool {
        if leg != nil { return true }
        guard enabled else { return false }
        if let last {
            return ChartTravel.shouldTravel(from: last, to: target, chosen: switches != lastSwitches,
                                            pageShowing: pageIsShowing, sourceShown: last.wasShown)
        }
        guard let from else { return false }
        return ChartTravel.shouldTravel(from: from, to: target, chosen: true, pageShowing: pageIsShowing, sourceShown: from.wasShown)
    }

    var body: some View {
        content()
            .environment(\.chartLabelsHidden, hidesLabels)
            .overlayPreferenceValue(ChartLabelAnchors.self) { anchors in
                GeometryReader { proxy in
                    let frames = ChartFrames(size: proxy.size, rects: anchors.mapValues { proxy[$0] })
                    let key = target.key
                    ZStack {
                        Color.clear
                            // Keyed on the chart too: two charts laid out alike are each kept.
                            .onChange(of: KeyedFrames(key: key, frames: frames), initial: true) { _, now in
                                seen.keep(now.frames, for: now.key)
                                // A new size or text size in mid-leg: the chart stands at rest.
                                if let leg, leg.target.key == now.key,
                                   !leg.cache.fits(size: now.frames.size, glyphSize: glyphSize, numeralSize: numeralSize) { finish() }
                            }
                        if let leg, let start {
                            let glyphSize = glyphSize, numeralSize = numeralSize
                            InkCanvas(start: start) { context, size, asked in
                                // The plan is made before the leg's clock starts.
                                let t = leg.cache.clock(asked) {
                                    _ = leg.cache.scene(for: leg, destination: frames, glyphSize: glyphSize, numeralSize: numeralSize,
                                                        in: context, size: size)
                                }
                                ChartTravel.draw(leg, destination: frames, glyphSize: glyphSize, numeralSize: numeralSize,
                                                 in: context, size: size, at: t)
                            }
                        }
                    }
                }
            }
            .onAppear {
                // Back on a screen already seen: the chart is where it was left.
                let first = last == nil
                last = target
                guard first, enabled, let from else { return }
                if ChartTravel.shouldTravel(from: from, to: target, chosen: true, pageShowing: pageIsShowing, sourceShown: from.wasShown) {
                    travel(from: from, delay: appearDelay)
                }
            }
            .onChange(of: target) { _, _ in
                let chosen = switches != lastSwitches
                lastSwitches = switches
                let leaving = last
                last = target
                if enabled, let leaving, ChartTravel.shouldTravel(from: leaving, to: target, chosen: chosen,
                                                                   pageShowing: pageIsShowing, sourceShown: leaving.wasShown) {
                    travel(from: leaving, delay: 0)
                } else {
                    finish()
                }
            }
            .onChange(of: switches) { _, now in
                // A switch to the chart already shown.
                if last == target { lastSwitches = now }
            }
            .onChange(of: pageIsShowing) { _, showing in
                if !showing { finish() }
            }
            .onDisappear(perform: finish)
    }

    /// From `leaving` to the chart shown now. A travel already playing gives
    /// way: the new one leaves from where it had drawn each label.
    private func travel(from leaving: ChartStop, delay: Double) {
        let fades = Theme.reducesMotion
        let leg: ChartLeg
        if let playing = self.leg, let start {
            leg = ChartLeg(interrupting: playing, at: Date.now.timeIntervalSince(start) - playing.cache.late, to: target, script: script, fades: fades)
        } else {
            leg = ChartLeg(from: leaving, to: target, script: script, fades: fades, source: seen.frames(for: leaving.key))
        }
        run?.cancel()
        // A zoomed chart comes back to rest first, and the travel plays at rest.
        let wait = delay + (zoom?.resetToRest() ?? 0)
        // In at full strength, even when the switch that started it animates.
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) {
            self.leg = leg
            start = .now.addingTimeInterval(wait)
        }
        run = Task {
            // The first frame builds the plan, which can start the clock late
            // and find a planet waiting a beat: these grow then.
            var slept = 0.0
            while slept < wait + leg.cache.late + leg.settles - 0.001 {
                let more = wait + leg.cache.late + leg.settles - slept
                try? await Task.sleep(for: .seconds(more))
                guard !Task.isCancelled else { return }
                slept += more
            }
            // As the reveal does: a light tap as it settles, never under
            // Reduce Motion, and never when nothing moved.
            if leg.tapsOnSettle { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            while slept < wait + leg.cache.late + leg.length - 0.001 {
                let more = wait + leg.cache.late + leg.length - slept
                try? await Task.sleep(for: .seconds(more))
                guard !Task.isCancelled else { return }
                slept += more
            }
            finish()
        }
    }

    private func finish() {
        run?.cancel()
        run = nil
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) {
            leg = nil
            start = nil
        }
    }
}
