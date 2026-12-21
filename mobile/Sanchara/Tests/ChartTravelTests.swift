import XCTest
import SwiftUI
@testable import Sanchara

@MainActor
final class ChartTravelTests: XCTestCase {
    private func planet(_ name: String, _ sign: String = "Aries", house: Int, retrograde: Bool = false) -> ChartPlanet {
        ChartPlanet(name: name, sign: sign, degree: 10, house: house, retrograde: retrograde, nakshatra: nil)
    }

    private func chart(_ ascendant: String, _ planets: [ChartPlanet]) -> NatalChart {
        NatalChart(tradition: "vedic", ascendant: .init(sign: ascendant, degree: 10), planets: planets,
                   moonSign: "Aries", sunSign: "Aries", ayanamsa: nil, dasha: nil, derived: nil)
    }

    /// Listed out of the traditional order on purpose.
    private var leaving: NatalChart {
        chart("Aries", [planet("Ketu", "Libra", house: 7), planet("Moon", "Taurus", house: 2),
                        planet("Sun", "Aries", house: 1), planet("Mars", "Leo", house: 5)])
    }

    private var opening: NatalChart {
        chart("Aries", [planet("Mars", "Virgo", house: 6), planet("Sun", "Aries", house: 1),
                        planet("Ketu", "Libra", house: 7), planet("Moon", "Cancer", house: 4)])
    }

    /// A stop for one of the invented charts, all of them the same person's.
    private func stop(_ chart: NatalChart, _ id: ChartID = .birth, marks: [String: [ChartMark]]? = [:],
                      person: NatalChart? = nil) -> ChartStop {
        ChartStop(id: id, chart: chart, marks: marks, birth: person ?? leaving)
    }

    // MARK: - Moves

    func testMovesFollowTheTraditionalOrder() {
        let moves = ChartTravel.moves(from: leaving, to: opening)
        XCTAssertEqual(moves.map(\.planet), ["Sun", "Moon", "Mars", "Ketu"])
        XCTAssertEqual(moves[1], ChartMove(planet: "Moon", from: 2, to: 4))
        XCTAssertEqual(moves[2], ChartMove(planet: "Mars", from: 5, to: 6))
    }

    func testAPlanetInTheSameHouseStays() {
        let moves = ChartTravel.moves(from: leaving, to: opening)
        XCTAssertEqual(moves.filter(\.stays).map(\.planet), ["Sun", "Ketu"])
    }

    // MARK: - Where a planet is

    func testAPathStartsWhereItLeavesEndsWhereItOpensAndBendsBetween() {
        let start = CGPoint(x: 40, y: 60), end = CGPoint(x: 240, y: 60)
        let at0 = ChartTravel.path(from: start, to: end, progress: 0, lift: 12)
        let at1 = ChartTravel.path(from: start, to: end, progress: 1, lift: 12)
        let middle = ChartTravel.path(from: start, to: end, progress: 0.5, lift: 12)
        XCTAssertEqual(at0.x, start.x, accuracy: 0.001)
        XCTAssertEqual(at0.y, start.y, accuracy: 0.001)
        XCTAssertEqual(at1.x, end.x, accuracy: 0.001)
        XCTAssertEqual(at1.y, end.y, accuracy: 0.001)
        // Halfway, it is the full lift to the left of the way it travels.
        XCTAssertEqual(middle.x, 140, accuracy: 0.001)
        XCTAssertEqual(middle.y, 48, accuracy: 0.001)
    }

    // MARK: - When

    func testTheLastPlanetStartsLateAndEveryPlanetIsHomeAtTheEnd() {
        XCTAssertEqual(ChartTravel.progress(of: 8, count: 9, at: ChartTravel.stagger * 8), 0)
        XCTAssertEqual(ChartTravel.progress(of: 8, count: 9, at: ChartTravel.duration), 1)
        for index in 0..<9 {
            XCTAssertEqual(ChartTravel.progress(of: index, count: 9, at: ChartTravel.duration), 1)
            XCTAssertEqual(ChartTravel.progress(of: index, count: 9, at: -1), 0)
        }
    }

    func testProgressOnlyEverGrows() {
        var last = 0.0
        for step in 0...60 {
            let now = ChartTravel.progress(of: 3, count: 9, at: Double(step) * 0.01)
            XCTAssertGreaterThanOrEqual(now, last)
            XCTAssertLessThanOrEqual(now, 1)
            last = now
        }
    }

    func testTheEasingIsTheAppsOwn() {
        // cubic-bezier(0.22, 1, 0.36, 1): well past halfway by a third of the time.
        XCTAssertEqual(ChartTravel.ease(0), 0, accuracy: 0.0001)
        XCTAssertEqual(ChartTravel.ease(1), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(ChartTravel.ease(0.33), 0.7)
    }

    // MARK: - Who sets off when

    func testASwapStartsTogether() {
        let moves = [ChartMove(planet: "Sun", from: 1, to: 7), ChartMove(planet: "Moon", from: 3, to: 9),
                     ChartMove(planet: "Mars", from: 7, to: 1)]
        let slots = ChartTravel.slots(moves)
        XCTAssertEqual(slots[0], slots[2])
    }

    func testAResidentLeavesNoLaterThanItsVisitorArrives() throws {
        let set = try fixture()
        let navamsa = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        for moves in [ChartTravel.moves(from: set.chart, to: navamsa.chart), ChartTravel.moves(from: navamsa.chart, to: set.chart),
                      ChartTravel.moves(from: converging.from, to: converging.to)] {
            let slots = ChartTravel.slots(moves)
            for (a, arrival) in moves.enumerated() where !arrival.stays {
                for (r, resident) in moves.enumerated() where resident.from == arrival.to && r != a {
                    XCTAssertLessThanOrEqual(slots[r], slots[a], "\(resident.planet) waits for \(arrival.planet)")
                }
            }
            XCTAssertTrue(slots.allSatisfy { $0 >= 0 && $0 <= moves.count - 1 })
        }
    }

    func testAStayerThatReslotsSetsOffAtOnce() {
        let moves = [ChartMove(planet: "Sun", from: 2, to: 5), ChartMove(planet: "Moon", from: 6, to: 6),
                     ChartMove(planet: "Mars", from: 4, to: 6), ChartMove(planet: "Saturn", from: 9, to: 9)]
        let slots = ChartTravel.slots(moves)
        XCTAssertEqual(slots[1], 0, "Moon re-slots as Mars arrives")
        XCTAssertEqual(slots[3], 3, "Saturn's house does not change, so it keeps its place in the order")
    }

    func testNoSlotIsPastTheLast() {
        let moves = (0..<9).map { ChartMove(planet: ChartPlanet.order[$0], from: $0 + 1, to: ($0 + 4) % 12 + 1) }
        XCTAssertTrue(ChartTravel.slots(moves).allSatisfy { $0 >= 0 && $0 <= 8 })
    }

    // MARK: - When a travel plays

    func testATravelPlaysForThePersonsOwnSwitch() {
        let a = stop(leaving), b = stop(opening, .varga("D9"))
        XCTAssertTrue(ChartTravel.shouldTravel(from: a, to: b, chosen: true, pageShowing: true, sourceShown: true))
        XCTAssertFalse(ChartTravel.shouldTravel(from: a, to: a, chosen: true, pageShowing: true, sourceShown: true))
        XCTAssertFalse(ChartTravel.shouldTravel(from: nil, to: b, chosen: true, pageShowing: true, sourceShown: true))
    }

    func testAnotherPersonsChartArrivesWithoutATravel() {
        let other = chart("Leo", [planet("Sun", house: 3)])
        let a = stop(leaving), b = stop(opening, .varga("D9"), person: other)
        XCTAssertFalse(ChartTravel.shouldTravel(from: a, to: b, chosen: true, pageShowing: true, sourceShown: true))
    }

    func testAChartThatArrivesByLoadingHasNoTravel() {
        XCTAssertFalse(ChartTravel.shouldTravel(from: stop(leaving), to: stop(opening, .varga("D9")),
                                                chosen: false, pageShowing: true, sourceShown: true))
    }

    func testNothingTravelsOnAPageThatIsNotShowing() {
        XCTAssertFalse(ChartTravel.shouldTravel(from: stop(leaving), to: stop(opening, .varga("D9")),
                                                chosen: true, pageShowing: false, sourceShown: true))
    }

    func testNothingTravelsFromAChartThatWasNeverShown() {
        XCTAssertFalse(ChartTravel.shouldTravel(from: stop(leaving), to: stop(opening, .varga("D9")),
                                                chosen: true, pageShowing: true, sourceShown: false))
    }

    func testAStepDoesNotWaitAndAPushDoes() {
        XCTAssertEqual(ChartScreen.travelDelay(left: .varga("D7")), 0)
        XCTAssertEqual(ChartScreen.travelDelay(left: nil), ChartTravel.appearDelay)
    }

    // MARK: - How long, and the tap

    func testTheLegEndsWhenItsLastPulseEnds() {
        // Every planet moves; only the Sun, first to land, is vargottama.
        let from = chart("Aries", ChartPlanet.order.enumerated().map { planet($1, house: $0 + 1) })
        let to = chart("Aries", ChartPlanet.order.enumerated().map { planet($1, house: ($0 + 3) % 12 + 1) })
        let leg = ChartLeg(from: stop(from), to: stop(to, .varga("D9"), marks: ["Sun": [.vargottama]]), script: .english, fades: false)
        let landings = ChartTravel.slots(leg.moves).map { ChartTravel.lands($0, count: leg.moves.count) }
        XCTAssertEqual(leg.length, max(landings.max() ?? 0, landings[0] + ChartTravel.pulse), accuracy: 0.0001)
        XCTAssertLessThanOrEqual(landings.max() ?? 0, ChartTravel.duration + 0.0001)
        XCTAssertTrue(leg.tapsOnSettle)
    }

    func testNoTapWhenNothingMoves() {
        let still = chart("Taurus", leaving.planets)
        let leg = ChartLeg(from: stop(leaving), to: stop(still, .moon), script: .english, fades: false)
        XCTAssertFalse(leg.tapsOnSettle)
    }

    // MARK: - Once per person

    func testTheSudarshanWheelDrawsItselfOncePerPerson() throws {
        try XCTSkipIf(Theme.reducesMotion, "Reduce Motion is on in this simulator")
        // `.onceEver` is kept in the defaults passed in: start from empty ones.
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "chart-travel-tests"))
        defaults.removePersistentDomain(forName: "chart-travel-tests")
        let key = ChartTravel.sudarshanKey(for: leaving)
        XCTAssertEqual(key, "sudarshan." + KundliReveal.key(for: leaving))
        XCTAssertTrue(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
        MotionGate.recordPlayed(key, .onceEver, defaults: defaults)
        XCTAssertFalse(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
        // A second person's wheel still draws itself.
        XCTAssertTrue(MotionGate.shouldPlay(ChartTravel.sudarshanKey(for: opening), .onceEver, defaults: defaults))
    }

    func testAshtakavargaCountsOncePerPerson() throws {
        try XCTSkipIf(Theme.reducesMotion, "Reduce Motion is on in this simulator")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "chart-travel-tests"))
        defaults.removePersistentDomain(forName: "chart-travel-tests")
        let key = ChartTravel.ashtakavargaKey(for: leaving)
        XCTAssertEqual(key, "ashtakavarga." + KundliReveal.key(for: leaving))
        XCTAssertTrue(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
        MotionGate.recordPlayed(key, .onceEver, defaults: defaults)
        XCTAssertFalse(MotionGate.shouldPlay(key, .onceEver, defaults: defaults))
    }

    // MARK: - Drawn frames

    private func fixture() throws -> ChartSet {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try JSONDecoder().decode(ChartSet.self, from: Data(contentsOf: root.appendingPathComponent("lib/charts/fixtures/chart-set.json")))
    }

    /// Runs `body` with the app in `code`, then puts the language back.
    private func inLanguage(_ code: String, _ body: () throws -> Void) rethrows {
        let start = AppLanguage.shared.code
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: "AppleLanguages")
        let shared = UserDefaults(suiteName: ChartCache.appGroup)
        let mirror = shared?.object(forKey: AppLanguage.mirrorKey)
        defer {
            AppLanguage.shared.apply(code: start)
            defaults.set(before, forKey: "AppleLanguages")
            shared?.set(mirror, forKey: AppLanguage.mirrorKey)
        }
        AppLanguage.shared.apply(code: code)
        try body()
    }

    private struct Pair {
        let from: NatalChart
        let to: NatalChart
        var fromMarks: [String: [ChartMark]]? = [:]
        var toMarks: [String: [ChartMark]]? = [:]
    }

    /// The birth chart giving way to the Navamsa, as the Charts tab's switch plays it.
    private func navamsa(script: NameScript = .english) throws -> Pair {
        let set = try fixture()
        let birth = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        let nine = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        return Pair(from: birth.chart, to: nine.chart, fromMarks: birth.marks, toMarks: nine.marks)
    }

    /// Two pairs of planets trading houses: across the chart top to bottom,
    /// and left to right.
    private var swapping: Pair {
        Pair(from: chart("Aries", [planet("Sun", house: 1), planet("Moon", house: 7), planet("Mars", house: 4), planet("Jupiter", house: 10)]),
             to: chart("Aries", [planet("Sun", house: 7), planet("Moon", house: 1), planet("Mars", house: 10), planet("Jupiter", house: 4)]))
    }

    /// Four planets from four houses into one, which already holds one.
    private var converging: Pair {
        Pair(from: chart("Aries", [planet("Sun", house: 2), planet("Moon", house: 5), planet("Mars", house: 8),
                                   planet("Mercury", house: 11), planet("Saturn", house: 7)]),
             to: chart("Cancer", [planet("Sun", house: 7), planet("Moon", house: 7), planet("Mars", house: 7),
                                  planet("Mercury", house: 7), planet("Saturn", house: 7)]))
    }

    /// Planets along the chart's top and bottom edges, arcing out toward
    /// them, with others in the order that keep the house they are in.
    private var edging: Pair {
        let staying = [planet("Mercury", house: 1), planet("Jupiter", house: 4), planet("Rahu", house: 10)]
        return Pair(from: chart("Aries", [planet("Sun", house: 2), planet("Moon", house: 2), planet("Mars", house: 2),
                                          planet("Venus", house: 8), planet("Saturn", house: 8)] + staying),
                    to: chart("Aries", [planet("Sun", house: 12), planet("Moon", house: 12), planet("Mars", house: 12),
                                        planet("Venus", house: 6), planet("Saturn", house: 6)] + staying))
    }

    /// Every planet keeps its house; only the signs turn.
    private var unmoved: Pair {
        Pair(from: leaving, to: chart("Gemini", leaving.planets))
    }

    private func leg(_ pair: Pair, fades: Bool = false, script: NameScript = .english, measured: Bool = false,
                     scale: CGFloat = 3) throws -> ChartLeg {
        ChartLeg(from: stop(pair.from, marks: pair.fromMarks), to: stop(pair.to, .varga("D9"), marks: pair.toMarks),
                 script: script, fades: fades,
                 source: measured ? try self.measured(pair.from, marks: pair.fromMarks, script: script, scale: scale) : nil)
    }

    private final class FramesBox { var frames: ChartFrames? }

    /// Where `chart` lays out its labels, as the host keeps them for the
    /// chart being left.
    private func measured(_ chart: NatalChart, marks: [String: [ChartMark]]?, script: NameScript, scale: CGFloat) throws -> ChartFrames {
        let box = FramesBox()
        _ = try image(KundliChartView(chart: chart, selected: .constant(nil), script: script, marks: marks)
            .overlayPreferenceValue(ChartLabelAnchors.self) { anchors in
                GeometryReader { proxy in
                    let _ = { box.frames = ChartFrames(size: proxy.size, rects: anchors.mapValues { proxy[$0] }) }()
                    Color.clear
                }
            }, scale: scale)
        return try XCTUnwrap(box.frames)
    }

    /// One frame of `leg` over the chart it opens, as the host lays them.
    private func framed(_ leg: ChartLeg, _ pair: Pair, at t: Double, script: NameScript = .english) -> some View {
        KundliChartView(chart: pair.to, selected: .constant(nil), script: script, marks: pair.toMarks)
            .travelFrame(leg, at: t, glyphSize: 15, numeralSize: 11)
    }

    private func image<V: View>(_ view: V, scale: CGFloat = 3, pad: CGFloat = 0) throws -> CGImage {
        let side = 320 + 2 * pad
        // In the app's language, as the app's root sets it.
        let renderer = ImageRenderer(content: view.frame(width: 320, height: 320).padding(pad)
            .frame(width: side, height: side).background(Theme.bg).environment(\.locale, L10n.locale))
        renderer.scale = scale
        return try XCTUnwrap(renderer.cgImage)
    }

    private func pixels(_ image: CGImage) throws -> [UInt8] {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }

    private func differing(_ a: [UInt8], _ b: [UInt8]) -> Int {
        guard a.count == b.count else { return Int.max }
        return stride(from: 0, to: a.count, by: 4).filter { index in
            (0..<3).contains { abs(Int(a[index + $0]) - Int(b[index + $0])) > 48 }
        }.count
    }

    /// The scene a leg built on its first frame.
    private func scene(_ leg: ChartLeg, _ pair: Pair) throws -> ChartScene {
        _ = try image(framed(leg, pair, at: 0))
        return try XCTUnwrap(leg.cache.scene)
    }

    /// Once the travel is over, what it draws is what the chart draws with
    /// no motion at all, at 2x and 3x, wherever the chart sits on the pixel
    /// grid, and in each language.
    func testASettledTravelIsTheChartAtRest() throws {
        func check(_ script: NameScript, scale: CGFloat, pad: CGFloat) throws {
            let pair = try navamsa()
            let settled = try pixels(image(framed(try leg(pair, script: script), pair, at: 10, script: script), scale: scale, pad: pad))
            let still = try pixels(image(KundliChartView(chart: pair.to, selected: .constant(nil), script: script, marks: pair.toMarks),
                                         scale: scale, pad: pad))
            XCTAssertEqual(differing(settled, still), 0, "\(script) at \(scale)x, \(pad) points in")
            // And it drew labels at all: the chart with its labels hidden differs widely.
            let bare = try pixels(image(KundliChartView(chart: pair.to, selected: .constant(nil), script: script, marks: pair.toMarks)
                .environment(\.chartLabelsHidden, true), scale: scale, pad: pad))
            XCTAssertGreaterThan(differing(bare, still), 1_000)
        }
        for scale in [CGFloat(2), 3] {
            for pad in [CGFloat(0), 10, 13] { try check(.english, scale: scale, pad: pad) }
        }
        try inLanguage("hi") { try check(.followingLanguage, scale: 3, pad: 10) }
        try inLanguage("gu") { try check(.followingLanguage, scale: 3, pad: 10) }
    }

    /// No label is drawn over another, nor over the sign number of a house it
    /// is leaving or entering, at any frame. Excluded: a planet crossing the
    /// sign number of a house it only passes over on its way, for a few frames.
    /// Rects are taken 0.5 point in on every side, so two labels that only
    /// touch, as the chart's own rows do, are not counted.
    func testATravelNeverDrawsALabelOverAnother() throws {
        let set = try fixture()
        let birth = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        let d7 = try XCTUnwrap(MainChart.reading(.varga("D7"), chart: set.chart, set: set))
        let d9 = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        let toSeven = Pair(from: birth.chart, to: d7.chart, fromMarks: birth.marks, toMarks: d7.marks)
        let broken = Pair(from: d7.chart, to: d9.chart, fromMarks: d7.marks, toMarks: d9.marks)
        // The pairs where a label in flight was held at the chart's edge.
        var atAnEdge: Set<String> = []
        for (pairName, pair) in [("navamsa", try navamsa()), ("swapping", swapping), ("converging", converging), ("unmoved", unmoved),
                                 ("edging", edging), ("D7 interrupted by D9", broken)] {
            for fades in [false, true] {
                let leg: ChartLeg
                if pairName == "D7 interrupted by D9" {
                    let first = ChartLeg(from: ChartStop(reading: birth), to: ChartStop(reading: d7), script: .english, fades: fades)
                    _ = try scene(first, toSeven)
                    leg = ChartLeg(interrupting: first, at: 0.3, to: ChartStop(reading: d9), script: .english, fades: fades)
                } else {
                    leg = try self.leg(pair, fades: fades)
                }
                let scene = try scene(leg, pair)
                var t = -0.1
                while t <= leg.length + 0.02 {
                    let items = ChartTravel.frame(scene, at: t).filter { $0.opacity > 0.05 }
                    let planets = items.filter(\.isPlanet), numerals = items.filter { !$0.isPlanet }
                    for item in planets where !item.atRest {
                        let r = item.rect, square = scene.rect
                        if min(r.minX - square.minX, square.maxX - r.maxX, r.minY - square.minY, square.maxY - r.maxY) < 0.01 {
                            atAnEdge.insert(pairName)
                        }
                    }
                    for (i, a) in planets.enumerated() {
                        for b in planets[(i + 1)...] where a.rect.insetBy(dx: 0.5, dy: 0.5).intersects(b.rect.insetBy(dx: 0.5, dy: 0.5)) {
                            XCTFail("\(pairName): \(a.name) over \(b.name) at \(String(format: "%.3f", t)) s\(fades ? ", fading" : "")")
                        }
                        let house = scene.house(at: a.centre)
                        guard let house, a.houses.contains(house) else { continue }
                        for numeral in numerals where numeral.house == house
                            && a.rect.insetBy(dx: 0.5, dy: 0.5).intersects(numeral.rect.insetBy(dx: 0.5, dy: 0.5)) {
                            XCTFail("\(pairName): \(a.name) over house \(house)'s number at \(String(format: "%.3f", t)) s\(fades ? ", fading" : "")")
                        }
                    }
                    t += 1.0 / 60
                }
            }
        }
        XCTAssertTrue(atAnEdge.contains("edging"), "a label is held at the chart's edge")
    }

    /// Under Reduce Motion nothing is translated, and the old and the new
    /// never show at once: the old goes, then the new comes.
    func testReduceMotionFadesOldOutThenNewIn() throws {
        let pair = try navamsa()
        let leg = try leg(pair, fades: true)
        let scene = try scene(leg, pair)
        var t = 0.0
        while t <= leg.length {
            let items = ChartTravel.frame(scene, at: t).filter { $0.opacity > 0.01 }
            XCTAssertTrue(items.allSatisfy(\.atRest), "something moves at \(t)")
            let old = items.contains { $0.end == .from && !$0.unchanged }, new = items.contains { $0.end == .to && !$0.unchanged }
            XCTAssertFalse(old && new, "both charts at \(t)")
            t += 1.0 / 120
        }
    }

    /// A planet that keeps its house may slide to its new place in it, and
    /// never leaves it.
    func testAPlanetThatStaysIsDrawnInItsHouseThroughout() throws {
        // The Sun keeps house 1 while the Moon and Mars come into it: its
        // place in the house's stack changes, so it is the kind that moves.
        let pair = Pair(from: chart("Aries", [planet("Sun", house: 1), planet("Moon", house: 2), planet("Mars", house: 12)]),
                        to: chart("Aries", [planet("Sun", house: 1), planet("Moon", house: 1), planet("Mars", house: 1)]))
        let leg = try leg(pair)
        let scene = try scene(leg, pair)
        let sun = try XCTUnwrap(scene.planets.first { $0.name == "Sun" })
        let from = try XCTUnwrap(sun.from), to = try XCTUnwrap(sun.to)
        XCTAssertGreaterThan(hypot(from.centre.x - to.centre.x, from.centre.y - to.centre.y), 2, "the Sun moves in its house")
        XCTAssertEqual(ChartTravel.slots(leg.moves)[0], 0)
        for step in 0...48 {
            for item in ChartTravel.frame(scene, at: Double(step) / 60) where item.name == "Sun" {
                XCTAssertEqual(scene.house(at: item.centre), 1, "Sun at \(step)")
            }
        }
    }

    func testAPlanetInOnlyOneChartFades() throws {
        let pair = Pair(from: chart("Aries", [planet("Sun", house: 1), planet("Uranus", house: 3)]),
                        to: chart("Aries", [planet("Sun", house: 4), planet("Neptune", house: 9)]))
        let leg = try leg(pair)
        let scene = try scene(leg, pair)
        let start = ChartTravel.frame(scene, at: 0), end = ChartTravel.frame(scene, at: leg.length)
        XCTAssertEqual(start.first { $0.name == "Uranus" }?.opacity ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(end.first { $0.name == "Uranus" }?.opacity ?? 0, 0, accuracy: 0.001)
        XCTAssertEqual(start.first { $0.name == "Neptune" }?.opacity ?? 0, 0, accuracy: 0.001)
        XCTAssertEqual(end.first { $0.name == "Neptune" }?.opacity ?? 0, 1, accuracy: 0.001)
    }

    /// The places and the text are worked out on the first frame and kept:
    /// sixty frames resolve each label once.
    func testSixtyFramesResolveEachLabelOnce() throws {
        let pair = try navamsa()
        let leg = try leg(pair)
        _ = try image(framed(leg, pair, at: 0))
        let first = leg.cache.resolves
        XCTAssertGreaterThan(first, 0)
        XCTAssertLessThanOrEqual(first, leg.cache.looks)
        for frame in 1..<60 { _ = try image(framed(leg, pair, at: Double(frame) / 60)) }
        XCTAssertEqual(leg.cache.resolves, first)
    }

    /// Interrupted, the new leg leaves from where each label was drawn.
    func testAnInterruptedTravelLeavesFromWhereItWas() throws {
        let set = try fixture()
        let a = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        // Not the Moon chart: in this fixture the Moon is in the lagna, so it is the birth chart.
        let b = try XCTUnwrap(MainChart.reading(.varga("D7"), chart: set.chart, set: set))
        let c = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        let first = ChartLeg(from: ChartStop(reading: a), to: ChartStop(reading: b), script: .english, fades: false)
        let firstPair = Pair(from: a.chart, to: b.chart, fromMarks: a.marks, toMarks: b.marks)
        let before = try scene(first, firstPair)
        let second = ChartLeg(interrupting: first, at: 0.3, to: ChartStop(reading: c), script: .english, fades: false)
        let secondPair = Pair(from: b.chart, to: c.chart, fromMarks: b.marks, toMarks: c.marks)
        let after = try scene(second, secondPair)
        let was = ChartTravel.frame(before, at: 0.3).filter { $0.isPlanet && $0.opacity > 0.5 }
        let now = ChartTravel.frame(after, at: 0).filter { $0.isPlanet && $0.opacity > 0.5 }
        XCTAssertEqual(Set(was.map(\.name)), Set(now.map(\.name)))
        for item in now {
            let old = try XCTUnwrap(was.first { $0.name == item.name })
            XCTAssertLessThanOrEqual(hypot(item.centre.x - old.centre.x, item.centre.y - old.centre.y), 1, item.name)
        }
    }

    /// Building the plan for a switch is a few hundred frames worked out and
    /// a few dozen orders scored, not thousands.
    func testBuildingTheNavamsaSceneIsCheap() throws {
        let pair = try navamsa()
        let leg = try leg(pair)
        ChartTravel.tally = (0, 0)
        _ = try scene(leg, pair)
        XCTAssertLessThanOrEqual(ChartTravel.tally.frames, 236)
        XCTAssertLessThanOrEqual(ChartTravel.tally.candidates, 195)
        // Under Reduce Motion nothing moves: no order is searched for and no
        // nudge worked out. The one frame is the picture's own.
        let fading = try self.leg(pair, fades: true)
        ChartTravel.tally = (0, 0)
        _ = try scene(fading, pair)
        XCTAssertEqual(ChartTravel.tally.candidates, 0)
        XCTAssertLessThanOrEqual(ChartTravel.tally.frames, 1)
    }

    /// The leg's clock starts once its scene is built: however long that
    /// takes, the first frame drawn is at the very start.
    func testTheClockStartsWhenThePlanIsReady() throws {
        let leg = try leg(swapping)
        var now = Date(timeIntervalSinceReferenceDate: 0)
        leg.cache.now = { now }
        // Asked to start now; the build takes 0.3 s.
        let first = leg.cache.clock(0) { now += 0.3 }
        XCTAssertLessThanOrEqual(first, 1.0 / 60)
        let second = leg.cache.clock(0.3 + 1.0 / 60) { XCTFail("built twice") }
        XCTAssertEqual(second, 1.0 / 60, accuracy: 0.001)
        // Built during a push's wait, the start keeps its time.
        let waiting = try self.leg(swapping)
        waiting.cache.now = { now }
        XCTAssertEqual(waiting.cache.clock(-0.35) { now += 0.1 }, -0.35, accuracy: 0.001)
        XCTAssertEqual(waiting.cache.clock(0) {}, 0, accuracy: 0.001)
    }

    /// A new size or text size in mid-leg ends it: the scene is never built
    /// again over other places. Labels settling into other places do not.
    func testANewSizeInMidLegEndsIt() throws {
        let pair = try navamsa()
        let leg = try leg(pair)
        let built = try scene(leg, pair)
        let size = try XCTUnwrap(leg.cache.builtFor).size
        XCTAssertTrue(leg.cache.fits(size: size, glyphSize: 15, numeralSize: 11))
        XCTAssertFalse(leg.cache.fits(size: CGSize(width: 300, height: 300), glyphSize: 15, numeralSize: 11))
        XCTAssertFalse(leg.cache.fits(size: size, glyphSize: 17, numeralSize: 11))
        XCTAssertFalse(leg.cache.fits(size: size, glyphSize: 15, numeralSize: 12))
        _ = try image(KundliChartView(chart: pair.to, selected: .constant(nil), marks: pair.toMarks)
            .travelFrame(leg, at: 0.1, glyphSize: 15, numeralSize: 11).frame(width: 300, height: 300))
        XCTAssertEqual(leg.cache.scene?.rect, built.rect)
    }

    // MARK: - The real switch

    /// A view in a window of the app's scene.
    private final class Mounted {
        let window: UIWindow
        init<V: View>(_ view: V, width: CGFloat = 390) {
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                window = UIWindow(windowScene: scene)
            } else {
                window = UIWindow()
            }
            window.frame = CGRect(x: 0, y: 0, width: width, height: 844)
            window.rootViewController = UIHostingController(rootView: view)
            window.makeKeyAndVisible()
        }

        var picture: CGImage? {
            UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }.cgImage
        }

        deinit { window.isHidden = true }
    }

    @Observable fileprivate final class Switch {
        var selection: ChartID
        var switches = 0
        init(_ selection: ChartID) { self.selection = selection }

        /// What the switch's button does: its own animation around the
        /// section's binding, which counts the move and sets the chart.
        func choose(_ id: ChartID) {
            withAnimation(Theme.snap) {
                switches += 1
                selection = id
            }
        }
    }

    /// The Charts tab's chart section as `MainChartSection` lays it out: the
    /// switch, and under it the chart panel with its travel host. The section
    /// keeps its count of moves to itself, and a hosted view has no
    /// accessibility tree to tap its buttons through, so the count is here.
    fileprivate struct Section: View {
        let set: ChartSet
        let store: ChartSetStore
        let model: Switch
        var body: some View {
            let options = MainChart.options(chart: set.chart, set: store.set(for: set.chart))
            let current = MainChart.current(model.selection, options: options)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    BrutSegmented(options: options.map { ($0, ChartCatalogue.entry($0).title) },
                                  selection: Binding(get: { current }, set: { id in
                                      model.switches += 1
                                      model.selection = id
                                  }))
                    ChartPanel(id: current, reading: MainChart.shown(current, chart: set.chart, set: store.set(for: set.chart)),
                               state: store.state(for: set.chart), timeKnown: options.count > 1, script: .english,
                               selectedHouse: .constant(nil), drawsItself: current == .birth, switches: model.switches)
                }
                .padding(16)
            }
            .background(Theme.bg)
        }
    }

    /// The section on `selection`, after the birth chart has drawn itself
    /// once, so the switch travels from it.
    private func section(_ selection: ChartID) async throws -> (ChartSet, Section) {
        let set = try fixture()
        let played = MotionGate.storageKey(KundliReveal.key(for: set.chart))
        let before = UserDefaults.standard.object(forKey: played)
        MotionGate.recordPlayed(KundliReveal.key(for: set.chart), .onceEver)
        addTeardownBlock { UserDefaults.standard.set(before, forKey: played) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("travel-\(UUID().uuidString)")
        let store = ChartSetStore(cache: ChartSetCache(directory: dir), fetch: { set })
        await store.load(for: set.chart)
        return (set, Section(set: set, store: store, model: Switch(selection)))
    }

    private func pause(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }

    /// The travel the switch starts is still playing 0.3 s later, and ends on
    /// its own with the Navamsa's own labels showing. The switch's own
    /// animation (its underline, the label rows' removals and insertions)
    /// never ends it.
    func testTheRealSwitchPlaysItsTravelToTheEnd() async throws {
        let (set, shown) = try await section(.birth)
        let birth = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        let nine = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        let length = ChartLeg(from: ChartStop(reading: birth, drawsItself: true), to: ChartStop(reading: nine),
                              script: .english, fades: false).length
        let still = Mounted(try await section(.varga("D9")).1)
        try await pause(1.5)
        let rest = try pixels(XCTUnwrap(still.picture))
        still.window.isHidden = true

        let mounted = Mounted(shown)
        try await pause(1.5)
        shown.model.choose(.varga("D9"))
        try await pause(0.3)
        let playing = try pixels(XCTUnwrap(mounted.picture))
        XCTAssertGreaterThan(differing(playing, rest), 200, "the travel is still playing 0.3 s after the switch")
        try await pause(length)
        let ended = try pixels(XCTUnwrap(mounted.picture))
        XCTAssertEqual(differing(ended, rest), 0, "by its length + 0.3 s the travel is over and the Navamsa's labels show")
    }

    /// A new size in mid-leg ends the leg at once: the chart stands at rest.
    func testTheRealSwitchStopsAtANewSize() async throws {
        let (_, shown) = try await section(.birth)
        let still = Mounted(try await section(.varga("D9")).1, width: 360)
        try await pause(1.5)
        let rest = try pixels(XCTUnwrap(still.picture))
        still.window.isHidden = true

        let mounted = Mounted(shown)
        try await pause(1.5)
        shown.model.choose(.varga("D9"))
        try await pause(0.1)
        mounted.window.frame.size.width = 360
        // Past the switch's own fades, well short of the leg's end.
        try await pause(0.25)
        let stopped = try pixels(XCTUnwrap(mounted.picture))
        XCTAssertEqual(differing(stopped, rest), 0, "the leg ended at the new size")
    }

    // MARK: - The start, and the ring of sign numbers

    /// Before the planets set off (a push's wait, a zoom coming back) and at
    /// the first frame, what the travel draws is the chart being left exactly
    /// as it draws itself: every label, every sign number at full strength.
    func testTheStartIsTheChartBeingLeft() throws {
        func check(_ name: String, _ pair: Pair, _ script: NameScript, scale: CGFloat) throws {
            let leg = try leg(pair, script: script, measured: true, scale: scale)
            let still = try pixels(image(KundliChartView(chart: pair.from, selected: .constant(nil), script: script, marks: pair.fromMarks),
                                         scale: scale))
            for t in [-0.2, 0] {
                let start = try pixels(image(framed(leg, pair, at: t, script: script), scale: scale))
                XCTAssertEqual(differing(start, still), 0, "\(name), \(script) at \(scale)x, \(t) s")
            }
        }
        for scale in [CGFloat(2), 3] {
            try check("navamsa", try navamsa(), .english, scale: scale)
            try check("swapping", swapping, .english, scale: scale)
        }
        for language in ["hi", "gu"] {
            try inLanguage(language) {
                for scale in [CGFloat(2), 3] {
                    try check("navamsa", try navamsa(script: .followingLanguage), .followingLanguage, scale: scale)
                    try check("swapping", swapping, .followingLanguage, scale: scale)
                }
            }
        }
    }

    /// While the travel waits, no sign number changes.
    func testNoNumberChangesBeforeTheStart() throws {
        for pair in [try navamsa(), swapping] {
            let leg = try leg(pair)
            let scene = try scene(leg, pair)
            let first = ChartTravel.frame(scene, at: -0.35).filter { !$0.isPlanet }
            XCTAssertEqual(first.count, 12)
            XCTAssertTrue(first.allSatisfy { $0.opacity == 1 })
            var t = -0.35
            while t <= 0 {
                let now = ChartTravel.frame(scene, at: t).filter { !$0.isPlanet }
                XCTAssertEqual(now.map(\.opacity), first.map(\.opacity), "at \(t)")
                XCTAssertEqual(now.map(\.centre), first.map(\.centre), "at \(t)")
                t += 1.0 / 60
            }
        }
    }

    /// The twelve numbers are one ring: no frame shows a sign twice, nor the
    /// old ring and the new at once.
    func testTheNumbersChangeAsOneRing() throws {
        let set = try fixture()
        let birth = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        let d7 = try XCTUnwrap(MainChart.reading(.varga("D7"), chart: set.chart, set: set))
        let d9 = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        func pair(_ a: ChartReading, _ b: ChartReading) -> Pair { Pair(from: a.chart, to: b.chart, fromMarks: a.marks, toMarks: b.marks) }
        let toNine = ChartLeg(from: ChartStop(reading: birth), to: ChartStop(reading: d9), script: .english, fades: false)
        let toSeven = ChartLeg(from: ChartStop(reading: birth), to: ChartStop(reading: d7), script: .english, fades: false)
        _ = try scene(toSeven, pair(birth, d7))
        let broken = ChartLeg(interrupting: toSeven, at: 0.3, to: ChartStop(reading: d9), script: .english, fades: false)
        for (name, leg, legPair) in [("birth to navamsa", toNine, pair(birth, d9)), ("birth to D7", toSeven, pair(birth, d7)),
                                     ("D7 interrupted by D9", broken, pair(d7, d9))] {
            let scene = try scene(leg, legPair)
            var t = 0.0, blank = 0.0
            while t <= leg.length + 0.02 {
                let numbers = ChartTravel.frame(scene, at: t).filter { !$0.isPlanet && $0.opacity > 0.05 }
                // The ring is blank only for a moment between the old and the new.
                if !numbers.contains(where: { !$0.unchanged }) { blank += 1.0 / 60 }
                let texts = numbers.compactMap { item -> String? in if case .numeral(let text, _, _) = item.look { text } else { nil } }
                XCTAssertEqual(Set(texts).count, texts.count, "\(name): a sign twice at \(String(format: "%.3f", t)) s: \(texts.sorted())")
                let old = numbers.contains { $0.end == .from }, new = numbers.contains { $0.end == .to && !$0.unchanged }
                XCTAssertFalse(old && new, "\(name): both rings at \(String(format: "%.3f", t)) s")
                t += 1.0 / 60
            }
            XCTAssertLessThan(blank, 1.5 / 60, "\(name): the ring shows no number for \(String(format: "%.3f", blank)) s")
        }
    }

    /// A planet stepping aside for another moves smoothly, and never out of
    /// the chart.
    func testANudgeNeverJumpsNorLeavesTheChart() throws {
        var largest: CGFloat = 0
        for (name, pair) in [("navamsa", try navamsa()), ("swapping", swapping), ("converging", converging), ("unmoved", unmoved)] {
            let leg = try leg(pair)
            let scene = try scene(leg, pair)
            var last: [String: CGPoint] = [:]
            var t = 0.0
            while t <= leg.length + 0.02 {
                var now: [String: CGPoint] = [:]
                for item in ChartTravel.frame(scene, at: t) where item.isPlanet && item.opacity > 0.05 {
                    let nudge = CGPoint(x: item.centre.x - item.path.x, y: item.centre.y - item.path.y)
                    now[item.name] = nudge
                    if let before = last[item.name] {
                        let jump = hypot(nudge.x - before.x, nudge.y - before.y)
                        largest = max(largest, jump)
                        XCTAssertLessThanOrEqual(jump, 3, "\(name): \(item.name) at \(String(format: "%.3f", t)) s")
                    }
                    XCTAssertTrue(scene.rect.insetBy(dx: -0.01, dy: -0.01).contains(item.rect), "\(name): \(item.name) out at \(t)")
                }
                last = now
                t += 1.0 / 120
            }
        }
        XCTAssertLessThanOrEqual(largest, 3)
    }

    /// Interrupted, a planet part-way through fading keeps the strength it
    /// had, and one part-way through its pulse keeps its size, easing back.
    func testAnInterruptionCarriesFadeAndPulse() throws {
        let fading = Pair(from: chart("Aries", [planet("Sun", house: 1), planet("Uranus", house: 3)]),
                          to: chart("Aries", [planet("Sun", house: 4)]))
        let first = try leg(fading)
        let before = try scene(first, fading)
        let was = try XCTUnwrap(ChartTravel.frame(before, at: 0.075).first { $0.name == "Uranus" })
        XCTAssertLessThan(was.opacity, 0.9)
        XCTAssertGreaterThan(was.opacity, 0.1)
        let second = ChartLeg(interrupting: first, at: 0.075, to: stop(chart("Aries", [planet("Sun", house: 7)]), .varga("D7")),
                              script: .english, fades: false)
        let after = try scene(second, Pair(from: fading.to, to: chart("Aries", [planet("Sun", house: 7)])))
        let now = try XCTUnwrap(ChartTravel.frame(after, at: 0).first { $0.name == "Uranus" })
        XCTAssertEqual(now.opacity, was.opacity, accuracy: 0.02)

        // The Navamsa's vargottama planets pulse as they land.
        let set = try fixture()
        let birth = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        let d7 = try XCTUnwrap(MainChart.reading(.varga("D7"), chart: set.chart, set: set))
        let nine = try navamsa()
        let toNine = try leg(nine)
        let nineScene = try scene(toNine, nine)
        var at = 0.0, big: ChartTravel.Item?
        for step in 0...60 {
            let t = Double(step) / 60
            if let item = ChartTravel.frame(nineScene, at: t).filter(\.isPlanet).max(by: { $0.scale < $1.scale }),
               item.scale > big?.scale ?? 1.05 { big = item; at = t }
        }
        let pulsing = try XCTUnwrap(big)
        let broken = ChartLeg(interrupting: toNine, at: at, to: ChartStop(reading: d7), script: .english, fades: false)
        let brokenScene = try scene(broken, Pair(from: nine.to, to: d7.chart, fromMarks: nine.toMarks, toMarks: d7.marks))
        let start = try XCTUnwrap(ChartTravel.frame(brokenScene, at: 0).first { $0.name == pulsing.name })
        XCTAssertEqual(start.scale, pulsing.scale, accuracy: 0.01)
        let settled = try XCTUnwrap(ChartTravel.frame(brokenScene, at: 0.1).first { $0.name == pulsing.name })
        XCTAssertEqual(settled.scale, 1, accuracy: 0.001)
        _ = birth
    }

    // MARK: - Pictures

    /// Writes frame strips into `CHART_SHOTS_DIR`; does nothing without it.
    func testWritesPicturesWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        func shoot(_ name: String, _ leg: ChartLeg, _ pair: Pair, at t: Double) throws {
            try KundliSnapshotTests.shoot(name, width: 340, framed(leg, pair, at: t).frame(width: 320, height: 320).padding(10))
        }
        let times = [0, 0.1, 0.15, 0.2, 0.3, 0.45, 0.6]
        let nine = try navamsa()
        let travel = try leg(nine, measured: true)
        for t in [-0.2] + times { try shoot("travel-\(Int(t * 1000)).png", travel, nine, at: t) }
        try shoot("travel-settled.png", travel, nine, at: 10)
        try KundliSnapshotTests.shoot("travel-still.png", width: 340,
            KundliChartView(chart: nine.to, selected: .constant(nil), marks: nine.toMarks).frame(width: 320, height: 320).padding(10))
        let swap = try leg(swapping, measured: true)
        for t in times.dropLast() { try shoot("swap-\(Int(t * 1000)).png", swap, swapping, at: t) }
        for t in [0.075, 0.15, 0.225] { try shoot("reduce-motion-\(Int(t * 1000)).png", try leg(nine, fades: true, measured: true), nine, at: t) }
        // A push waits 0.35 s with the birth chart drawn: 0.2 s into it.
        try shoot("push-200.png", travel, nine, at: 0.2 - ChartTravel.appearDelay)

        // A step from D7 to D9, at its first frame.
        let set = try fixture()
        let d7 = try XCTUnwrap(MainChart.reading(.varga("D7"), chart: set.chart, set: set))
        let d9 = try XCTUnwrap(MainChart.reading(.varga("D9"), chart: set.chart, set: set))
        let step = Pair(from: d7.chart, to: d9.chart, fromMarks: d7.marks, toMarks: d9.marks)
        try shoot("step-d7-d9-0.png", ChartLeg(from: ChartStop(reading: d7), to: ChartStop(reading: d9), script: .english, fades: false), step, at: 0)

        // Birth to D7, interrupted by Navamsa at 0.3 s.
        let a = try XCTUnwrap(MainChart.reading(.birth, chart: set.chart, set: set))
        let b = d7
        let first = ChartLeg(from: ChartStop(reading: a), to: ChartStop(reading: b), script: .english, fades: false)
        let firstPair = Pair(from: a.chart, to: b.chart, fromMarks: a.marks, toMarks: b.marks)
        try shoot("interrupt-before-300.png", first, firstPair, at: 0.3)
        let second = ChartLeg(interrupting: first, at: 0.3, to: ChartStop(reading: d9), script: .english, fades: false)
        let secondPair = Pair(from: b.chart, to: d9.chart, fromMarks: b.marks, toMarks: d9.marks)
        for frame in 0..<3 { try shoot("interrupt-after-\(frame).png", second, secondPair, at: Double(frame) / 60) }
    }
}
