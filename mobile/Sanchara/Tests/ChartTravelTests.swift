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

    func testAMoveStartsAtTheHouseItLeavesAndEndsAtTheOneItOpens() {
        let rect = CGRect(x: 20, y: 40, width: 300, height: 300)
        let move = ChartMove(planet: "Moon", from: 2, to: 4)
        let start = KundliGeometry.labelAnchor(house: 2), end = KundliGeometry.labelAnchor(house: 4)
        let at0 = ChartTravel.point(for: move, progress: 0, in: rect)
        let at1 = ChartTravel.point(for: move, progress: 1, in: rect)
        XCTAssertEqual(at0.x, 20 + start.x * 300, accuracy: 0.001)
        XCTAssertEqual(at0.y, 40 + start.y * 300, accuracy: 0.001)
        XCTAssertEqual(at1.x, 20 + end.x * 300, accuracy: 0.001)
        XCTAssertEqual(at1.y, 40 + end.y * 300, accuracy: 0.001)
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

    /// Every planet keeps its house; only the signs turn.
    private var unmoved: Pair {
        Pair(from: leaving, to: chart("Gemini", leaving.planets))
    }

    private func leg(_ pair: Pair, fades: Bool = false, script: NameScript = .english) -> ChartLeg {
        ChartLeg(from: stop(pair.from, marks: pair.fromMarks), to: stop(pair.to, .varga("D9"), marks: pair.toMarks),
                 script: script, fades: fades)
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
            let settled = try pixels(image(framed(leg(pair, script: script), pair, at: 10, script: script), scale: scale, pad: pad))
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
        for (pairName, pair) in [("navamsa", try navamsa()), ("swapping", swapping), ("converging", converging), ("unmoved", unmoved)] {
            for fades in [false, true] {
                let leg = leg(pair, fades: fades)
                let scene = try scene(leg, pair)
                var t = -0.1
                while t <= leg.length + 0.02 {
                    let items = ChartTravel.frame(scene, at: t).filter { $0.opacity > 0.05 }
                    let planets = items.filter(\.isPlanet), numerals = items.filter { !$0.isPlanet }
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
    }

    /// Under Reduce Motion nothing is translated, and the old and the new
    /// never show at once: the old goes, then the new comes.
    func testReduceMotionFadesOldOutThenNewIn() throws {
        let pair = try navamsa()
        let leg = leg(pair, fades: true)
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
        let pair = Pair(from: leaving, to: opening)
        let leg = leg(pair)
        let scene = try scene(leg, pair)
        for step in 0...48 {
            for item in ChartTravel.frame(scene, at: Double(step) / 60) where item.name == "Sun" || item.name == "Ketu" {
                XCTAssertEqual(scene.house(at: item.centre), item.name == "Sun" ? 1 : 7, "\(item.name) at \(step)")
            }
        }
    }

    func testAPlanetInOnlyOneChartFades() throws {
        let pair = Pair(from: chart("Aries", [planet("Sun", house: 1), planet("Uranus", house: 3)]),
                        to: chart("Aries", [planet("Sun", house: 4), planet("Neptune", house: 9)]))
        let leg = leg(pair)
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
        let leg = leg(pair)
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

    // MARK: - Pictures

    /// Writes frame strips into `CHART_SHOTS_DIR`; does nothing without it.
    func testWritesPicturesWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"]?.isEmpty == false else { return }
        func shoot(_ name: String, _ leg: ChartLeg, _ pair: Pair, at t: Double) throws {
            try KundliSnapshotTests.shoot(name, width: 340, framed(leg, pair, at: t).frame(width: 320, height: 320).padding(10))
        }
        let times = [0, 0.1, 0.15, 0.2, 0.3, 0.45, 0.6]
        let nine = try navamsa()
        for t in times { try shoot("travel-\(Int(t * 1000)).png", leg(nine), nine, at: t) }
        try shoot("travel-settled.png", leg(nine), nine, at: 10)
        try KundliSnapshotTests.shoot("travel-still.png", width: 340,
            KundliChartView(chart: nine.to, selected: .constant(nil), marks: nine.toMarks).frame(width: 320, height: 320).padding(10))
        for t in times { try shoot("swap-\(Int(t * 1000)).png", leg(swapping), swapping, at: t) }
        for t in [0.075, 0.15, 0.225] { try shoot("reduce-motion-\(Int(t * 1000)).png", leg(nine, fades: true), nine, at: t) }
        // A push waits 0.35 s with the birth chart drawn: 0.2 s into it.
        try shoot("push-200.png", leg(nine), nine, at: 0.2 - ChartTravel.appearDelay)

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
