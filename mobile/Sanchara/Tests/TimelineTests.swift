import XCTest
@testable import Sanchara

/// The timeline's pure logic: how a period reports its span, how far through it
/// we are, and how a moment is labelled. The rendering is not tested; these are
/// the parts that would be wrong silently.
final class TimelineTests: XCTestCase {

    private func band(
        lord: String = "Venus",
        start: String = "1997-01-01",
        end: String = "2017-01-01",
        isCurrent: Bool = false,
        isPast: Bool = false,
        eventCount: Int = 0
    ) -> DashaBand {
        DashaBand(
            lord: lord, start: start, end: end, antardashas: [],
            isCurrent: isCurrent, isPast: isPast, eventCount: eventCount
        )
    }

    func testBandReportsLengthInWholeYears() {
        XCTAssertEqual(band(start: "1997-01-01", end: "2017-01-01").years, 20)
        XCTAssertEqual(band(start: "1990-01-01", end: "1996-12-31").years, 7)
    }

    func testBandYearLabelsComeOffTheISODates() {
        let b = band(start: "1997-03-04", end: "2017-11-02")
        XCTAssertEqual(b.startYear, "1997")
        XCTAssertEqual(b.endYear, "2017")
    }

    func testProgressThroughTheCurrentPeriod() {
        let b = band(start: "2000-01-01", end: "2020-01-01")
        XCTAssertEqual(b.progress(today: "2010-01-01"), 0.5, accuracy: 0.01)
        XCTAssertEqual(b.progress(today: "2000-01-01"), 0)
        XCTAssertEqual(b.progress(today: "2020-01-01"), 1)
    }

    /// A date outside the band must pin the bar to an end, not overflow it.
    func testProgressClampsOutsideThePeriod() {
        let b = band(start: "2000-01-01", end: "2020-01-01")
        XCTAssertEqual(b.progress(today: "1990-01-01"), 0)
        XCTAssertEqual(b.progress(today: "2030-01-01"), 1)
    }

    func testProgressIsZeroForAZeroLengthBand() {
        XCTAssertEqual(band(start: "2000-01-01", end: "2000-01-01").progress(today: "2000-01-01"), 0)
    }

    private func event(
        occurredOn: String = "2020-06-01",
        precision: String = "month",
        mahadasha: String? = "Sun",
        antardasha: String? = "Venus"
    ) -> LifeEvent {
        LifeEvent(
            id: "e1", occurredOn: occurredOn, precision: precision, title: "Something",
            note: nil, source: "manual", mahadasha: mahadasha, antardasha: antardasha
        )
    }

    func testEventNamesTheDashaPairItFellIn() {
        XCTAssertEqual(event().duringLabel, "during Sun–Venus")
    }

    func testEventWithOnlyAMahadashaNamesJustThat() {
        XCTAssertEqual(event(antardasha: nil).duringLabel, "during Sun")
    }

    func testEventOutsideTheComputedSpanClaimsNoPeriod() {
        XCTAssertNil(event(mahadasha: nil, antardasha: nil).duringLabel)
    }

    /// The honesty rule: a year-precision memory must not render a month or a
    /// day the user never gave us.
    func testDateIsRenderedOnlyToThePrecisionGiven() {
        let year = event(occurredOn: "2020-01-01", precision: "year").dateLabel
        let month = event(occurredOn: "2020-06-01", precision: "month").dateLabel
        let day = event(occurredOn: "2020-06-15", precision: "day").dateLabel

        XCTAssertTrue(year.contains("2020"))
        XCTAssertFalse(year.contains("1"), "a year label must not leak a day or month number")
        XCTAssertGreaterThan(month.count, year.count)
        XCTAssertGreaterThan(day.count, month.count)
    }

    func testUnknownPrecisionFallsBackToTheFullDate() {
        let label = event(occurredOn: "2020-06-15", precision: "nonsense").dateLabel
        XCTAssertGreaterThan(label.count, 4)
    }

    func testDatesParseInUTCNotTheDeviceZone() {
        let parsed = TimelineDate.parse("2020-06-15")
        XCTAssertNotNil(parsed)
        XCTAssertEqual(TimelineDate.format(parsed!), "2020-06-15")
    }

    func testMalformedDatesParseToNothingRatherThanToday() {
        XCTAssertNil(TimelineDate.parse("not a date"))
        XCTAssertNil(TimelineDate.parse(""))
    }

    // MARK: - The third level

    private func decodeBand(_ sub: String) throws -> DashaBand {
        let json = """
        {"lord":"Venus","start":"2020-01-01","end":"2040-01-01","isCurrent":true,"isPast":false,"eventCount":0,
         "antardashas":[\(sub)]}
        """
        return try JSONDecoder().decode(DashaBand.self, from: Data(json.utf8))
    }

    func testSubPeriodDecodesItsThirdLevel() throws {
        let b = try decodeBand("""
        {"lord":"Sun","start":"2027-03-05","end":"2027-09-01",
         "pratyantars":[{"lord":"Sun","start":"2027-03-05","end":"2027-04-21"},
                        {"lord":"Moon","start":"2027-04-21","end":"2027-06-01"}]}
        """)
        let third = try XCTUnwrap(b.antardashas.first?.pratyantars)
        XCTAssertEqual(third.map(\.lord), ["Sun", "Moon"])
        XCTAssertEqual(third.first?.start, "2027-03-05")
        XCTAssertEqual(third.first?.end, "2027-04-21")
    }

    /// An older server, and payloads cached before this field existed, have no
    /// key: the whole timeline must still decode.
    func testSubPeriodWithoutThirdLevelDecodesAsNil() throws {
        let b = try decodeBand(#"{"lord":"Sun","start":"2027-03-05","end":"2027-09-01"}"#)
        XCTAssertEqual(b.antardashas.count, 1)
        XCTAssertNil(b.antardashas[0].pratyantars)
    }

    @MainActor
    func testThirdLevelRangeFollowsThePhonesRegion() {
        let app = AppLanguage.shared
        let startCode = app.code, startDevice = app.device
        defer { app.apply(code: startCode); app.device = startDevice }
        app.apply(code: "en")
        let p = Pratyantar(lord: "Sun", start: "2027-03-05", end: "2027-04-21")
        app.device = Locale(identifier: "en_IN")
        XCTAssertEqual(p.rangeLabel, "5 Mar 2027 to 21 Apr 2027")
        let sub = DashaBand.SubPeriod(lord: "Sun", start: "2027-03-05", end: "2027-09-01", pratyantars: nil)
        XCTAssertEqual(sub.rangeLabel, "Mar 2027 to Sep 2027")
        app.device = Locale(identifier: "en_US")
        XCTAssertEqual(p.rangeLabel, "Mar 5, 2027 to Apr 21, 2027")
        XCTAssertEqual(sub.rangeLabel, "Mar 2027 to Sep 2027")
    }

    /// "to" is a catalog string, so Hindi and Gujarati put it where their
    /// grammar wants it, and a day never slips across the date line.
    @MainActor
    func testThirdLevelRangeWordsComeFromTheCatalog() {
        let app = AppLanguage.shared
        let startCode = app.code, startDevice = app.device
        defer { app.apply(code: startCode); app.device = startDevice }
        app.device = Locale(identifier: "en_IN")
        let p = Pratyantar(lord: "Sun", start: "2027-03-05", end: "2027-04-21")
        app.apply(code: "hi")
        XCTAssertTrue((p.rangeLabel ?? "").hasSuffix(" तक"), p.rangeLabel ?? "")
        XCTAssertTrue((p.rangeLabel ?? "").contains(" से "), p.rangeLabel ?? "")
        app.apply(code: "gu")
        XCTAssertTrue((p.rangeLabel ?? "").hasSuffix(" સુધી"), p.rangeLabel ?? "")
        XCTAssertTrue((p.rangeLabel ?? "").contains(" થી "), p.rangeLabel ?? "")
    }

    func testPratyantarContainsToday() {
        let p = Pratyantar(lord: "Sun", start: "2027-03-05", end: "2027-04-21")
        XCTAssertTrue(p.contains(today: "2027-03-05"))
        XCTAssertTrue(p.contains(today: "2027-04-20"))
        XCTAssertFalse(p.contains(today: "2027-04-21"))
        XCTAssertFalse(p.contains(today: "2027-03-04"))
    }

    // MARK: - Lenient third level

    private func pratyantars(_ value: String) throws -> [Pratyantar]? {
        let b = try decodeBand(#"{"lord":"Sun","start":"2027-03-05","end":"2027-09-01","pratyantars":\#(value)}"#)
        return b.antardashas[0].pratyantars
    }

    func testThirdLevelNullAndEmptyAreHarmless() throws {
        XCTAssertNil(try pratyantars("null"))
        XCTAssertEqual(try pratyantars("[]"), [])
    }

    func testABadThirdLevelEntryDropsItselfOnly() throws {
        XCTAssertEqual(try pratyantars(#"[{"lord":"Sun","start":"2027-03-05"}]"#), [])
        XCTAssertEqual(try pratyantars(#"[{"lord":"Sun","start":20270305,"end":"2027-04-21"}]"#), [])
        let mixed = try XCTUnwrap(try pratyantars("""
        [{"lord":"Sun","start":"2027-03-05","end":"2027-04-21"},
         {"lord":"Moon","start":"2027-04-21"},
         7,
         {"lord":"Mars","start":"2027-05-01","end":"2027-06-01"}]
        """))
        XCTAssertEqual(mixed.map(\.lord), ["Sun", "Mars"])
    }

    func testAThirdLevelOfTheWrongShapeIsNilAndTheRestDecodes() throws {
        XCTAssertNil(try pratyantars(#""soon""#))
        XCTAssertNil(try pratyantars(#"{"lord":"Sun"}"#))
        let b = try decodeBand(#"{"lord":"Sun","start":"2027-03-05","end":"2027-09-01","pratyantars":"x"}"#)
        XCTAssertEqual(b.antardashas[0].lord, "Sun")
    }

    func testASubPeriodOwnFieldsStayRequired() {
        XCTAssertThrowsError(try decodeBand(#"{"lord":"Sun","start":"2027-03-05"}"#))
    }

    func testSubPeriodIdAndHasThirdLevel() {
        let p = Pratyantar(lord: "Sun", start: "2027-03-05", end: "2027-04-21")
        let with = DashaBand.SubPeriod(lord: "Moon", start: "2027-03-05", end: "2027-09-01", pratyantars: [p])
        XCTAssertEqual(with.id, "Moon-2027-03-05")
        XCTAssertTrue(with.hasThirdLevel)
        XCTAssertFalse(DashaBand.SubPeriod(lord: "Moon", start: "a", end: "b", pratyantars: []).hasThirdLevel)
        XCTAssertFalse(DashaBand.SubPeriod(lord: "Moon", start: "a", end: "b", pratyantars: nil).hasThirdLevel)
    }

    @MainActor
    func testAnUnparseableOrSameDayRangeReadsSensibly() {
        let app = AppLanguage.shared
        let startCode = app.code, startDevice = app.device
        defer { app.apply(code: startCode); app.device = startDevice }
        app.apply(code: "en"); app.device = Locale(identifier: "en_IN")
        XCTAssertNil(Pratyantar(lord: "Sun", start: "invalid", end: "2027-04-21").rangeLabel)
        XCTAssertNil(Pratyantar(lord: "Sun", start: "", end: "").rangeLabel)
        XCTAssertEqual(Pratyantar(lord: "Sun", start: "2027-03-05", end: "2027-03-05").rangeLabel, "5 Mar 2027")
    }

    /// Calendar days are read and written in UTC, so the phone's zone cannot
    /// move a day.
    @MainActor
    func testTheRangeDoesNotDependOnTheTimeZone() {
        let app = AppLanguage.shared
        let startCode = app.code, startDevice = app.device
        let zone = NSTimeZone.default
        defer { app.apply(code: startCode); app.device = startDevice; NSTimeZone.default = zone }
        app.apply(code: "en"); app.device = Locale(identifier: "en_IN")
        let p = Pratyantar(lord: "Sun", start: "2027-03-05", end: "2027-04-21")
        for id in ["Pacific/Auckland", "America/Los_Angeles"] {
            NSTimeZone.default = TimeZone(identifier: id)!
            XCTAssertEqual(p.rangeLabel, "5 Mar 2027 to 21 Apr 2027", id)
        }
    }

    // MARK: - The chat chart block's dasha range

    @MainActor
    func testChatDashaRangeReadsAsADate() {
        let app = AppLanguage.shared
        let startCode = app.code, startDevice = app.device
        defer { app.apply(code: startCode); app.device = startDevice }
        let period = ChartBlock.Period(lord: "Moon", start: "2027-03-05", end: "2027-09-01")
        app.apply(code: "en")
        app.device = Locale(identifier: "en_IN")
        XCTAssertEqual(period.rangeLabel, "Mar 2027 to Sep 2027")
        app.device = Locale(identifier: "en_US")
        XCTAssertEqual(period.rangeLabel, "Mar 2027 to Sep 2027")
        app.apply(code: "hi")
        XCTAssertTrue((period.rangeLabel ?? "").hasSuffix(" तक"), period.rangeLabel ?? "")
        XCTAssertFalse((period.rangeLabel ?? "").contains("2027-03"))
        XCTAssertNil(ChartBlock.Period(lord: "Moon", start: "soon", end: "2027-09-01").rangeLabel)
    }
}
