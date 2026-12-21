import SwiftUI
import XCTest
@testable import Sanchara

/// Renders the kundli to a PNG so it can be looked at.
///
/// Not an assertion about pixels — a snapshot test that fails whenever anyone
/// touches a colour is a test that gets deleted. This exists so the diagram can
/// be inspected during development without launching the app and signing in,
/// and it asserts only that something was drawn.
final class KundliSnapshotTests: XCTestCase {

    @MainActor
    func testRendersTheChart() throws {
        let chart = NatalChart(
            tradition: "vedic",
            ascendant: .init(sign: "Scorpio", degree: 14.5),
            planets: [
                ChartPlanet(name: "Sun", sign: "Leo", degree: 21.4, house: 10, retrograde: false, nakshatra: "Purva Phalguni"),
                ChartPlanet(name: "Moon", sign: "Cancer", degree: 3.1, house: 9, retrograde: false, nakshatra: "Punarvasu"),
                ChartPlanet(name: "Mercury", sign: "Virgo", degree: 8.9, house: 11, retrograde: true, nakshatra: "Uttara Phalguni"),
                ChartPlanet(name: "Venus", sign: "Leo", degree: 28.2, house: 10, retrograde: false, nakshatra: "Uttara Phalguni"),
                ChartPlanet(name: "Mars", sign: "Scorpio", degree: 2.7, house: 1, retrograde: false, nakshatra: "Vishakha"),
                ChartPlanet(name: "Jupiter", sign: "Pisces", degree: 17.0, house: 5, retrograde: false, nakshatra: "Revati"),
                ChartPlanet(name: "Saturn", sign: "Aquarius", degree: 11.6, house: 4, retrograde: true, nakshatra: "Shatabhisha"),
                ChartPlanet(name: "Rahu", sign: "Taurus", degree: 19.3, house: 7, retrograde: false, nakshatra: "Mrigashira"),
                ChartPlanet(name: "Ketu", sign: "Scorpio", degree: 19.3, house: 1, retrograde: false, nakshatra: "Jyeshtha"),
            ],
            moonSign: "Cancer",
            sunSign: "Leo",
            ayanamsa: 24.17,
            dasha: DashaInfo(
                mahadasha: "Venus", mahadashaStart: "2012-04-01", mahadashaEnd: "2032-04-01",
                antardasha: "Mercury", antardashaStart: "2025-02-01", antardashaEnd: "2027-12-01"
            ),
            derived: nil
        )

        let view = KundliChartView(chart: chart, selected: .constant(nil))
            .frame(width: 340, height: 340)
            .padding(20)
            .background(Theme.bg)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.uiImage, "the chart rendered to nothing")
        let png = try XCTUnwrap(image.pngData())
        XCTAssertGreaterThan(png.count, 2_000, "the chart rendered but appears blank")

        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kundli-chart.png")
        try png.write(to: url)
        print("KUNDLI_SNAPSHOT_PATH=\(url.path)")
    }

    // MARK: - Pictures to look at

    /// An invented chart with a crowded house (11) and empty ones (2, 6, 7, 8, 10).
    static let shotChart = NatalChart(
        tradition: "vedic",
        ascendant: .init(sign: "Leo", degree: 9.2),
        planets: [
            ChartPlanet(name: "Sun", sign: "Aries", degree: 12.4, house: 9, retrograde: false, nakshatra: "Ashwini"),
            ChartPlanet(name: "Moon", sign: "Scorpio", degree: 4.8, house: 4, retrograde: false, nakshatra: "Anuradha"),
            ChartPlanet(name: "Mercury", sign: "Gemini", degree: 21.0, house: 11, retrograde: false, nakshatra: "Punarvasu"),
            ChartPlanet(name: "Venus", sign: "Gemini", degree: 6.3, house: 11, retrograde: false, nakshatra: "Mrigashira"),
            ChartPlanet(name: "Mars", sign: "Gemini", degree: 15.7, house: 11, retrograde: false, nakshatra: "Ardra"),
            ChartPlanet(name: "Jupiter", sign: "Leo", degree: 27.5, house: 1, retrograde: false, nakshatra: "Uttara Phalguni"),
            ChartPlanet(name: "Saturn", sign: "Libra", degree: 18.9, house: 3, retrograde: true, nakshatra: "Swati"),
            ChartPlanet(name: "Rahu", sign: "Gemini", degree: 2.2, house: 11, retrograde: false, nakshatra: "Mrigashira"),
            ChartPlanet(name: "Ketu", sign: "Sagittarius", degree: 2.2, house: 5, retrograde: false, nakshatra: "Mula"),
        ],
        moonSign: "Scorpio",
        sunSign: "Aries",
        ayanamsa: 24.2,
        dasha: nil,
        derived: nil
    )

    /// Writes a PNG of `view` into the folder named by `CHART_SHOTS_DIR`, and
    /// does nothing when it is not set, so the suite never writes there.
    @MainActor
    static func shoot<V: View>(_ name: String, width: CGFloat = 360, _ view: V) throws {
        guard let dir = ProcessInfo.processInfo.environment["CHART_SHOTS_DIR"], !dir.isEmpty else { return }
        let renderer = ImageRenderer(content: view.frame(width: width).background(Theme.bg))
        renderer.scale = 3
        let png = try XCTUnwrap(renderer.uiImage?.pngData())
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
    }

    static let shotMarks: [String: [ChartMark]] = [
        "Sun": [.exalted],
        "Moon": [.debilitated],
        "Saturn": [.exalted, .retrograde],
        "Mars": [.moved],
        "Venus": [.vargottama],
        "Mercury": [.own, .combust],
    ]

    /// The planets on an invented day, laid over the birth chart.
    static let shotOverlay: [ChartPlanet] = [
        ("Sun", 5), ("Moon", 2), ("Mercury", 5), ("Venus", 6), ("Mars", 7),
        ("Jupiter", 11), ("Saturn", 8), ("Rahu", 8), ("Ketu", 2),
    ].map { name, house in
        ChartPlanet(name: name, sign: "Aries", degree: 10, house: house, retrograde: name == "Jupiter" || name == "Rahu", nakshatra: nil)
    }

    @MainActor
    func testRendersMarksDegreesAndASecondLayer() throws {
        let view = KundliChartView(
            chart: Self.shotChart, selected: .constant(nil),
            marks: Self.shotMarks, showsDegrees: true, overlay: Self.shotOverlay
        )
        .frame(width: 340, height: 340)
        .background(Theme.bg)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let png = try XCTUnwrap(renderer.uiImage?.pngData())
        XCTAssertGreaterThan(png.count, 2_000, "the chart rendered but appears blank")
    }

    @MainActor
    func testWritesPicturesWhenAsked() throws {
        let chart = Self.shotChart
        try Self.shoot("plain.png", KundliChartView(chart: chart, selected: .constant(nil)).padding(10))
        try Self.shoot("marks.png", VStack(spacing: 12) {
            KundliChartView(chart: chart, selected: .constant(nil), marks: Self.shotMarks)
            ChartKey(
                planets: chart.planets.map(\.name), hasRetrograde: true, script: .english,
                marks: Self.shotMarks.values.flatMap { $0 }, open: true
            )
        }.padding(10))
        try Self.shoot("overlay.png", VStack(spacing: 12) {
            KundliChartView(chart: chart, selected: .constant(nil), marks: Self.shotMarks, showsDegrees: true, overlay: Self.shotOverlay)
            ChartKey(
                planets: chart.planets.map(\.name), hasRetrograde: true, script: .english,
                marks: Self.shotMarks.values.flatMap { $0 }, hasOverlay: true, open: true
            )
        }.padding(10))
        try Self.shoot("overlay-large.png", width: 700, KundliChartView(
            chart: chart, selected: .constant(nil), marks: Self.shotMarks, showsDegrees: true, overlay: Self.shotOverlay
        ).padding(10))
    }
}
