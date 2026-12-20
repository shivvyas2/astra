import XCTest
@testable import Sanchara

/// Dates are written the way the phone's region writes them (month first in
/// the United States, day first in India and Britain) while the words stay in
/// the app's language.
@MainActor
final class RegionDateTests: XCTestCase {

    private let utc = TimeZone(identifier: "UTC")!
    /// 18 December 2026, 15:30 UTC.
    private let instant = ISO8601DateFormatter().date(from: "2026-12-18T15:30:00Z")!

    private var savedDevice: Locale!

    override func setUp() async throws {
        savedDevice = AppLanguage.shared.device
    }

    override func tearDown() async throws {
        AppLanguage.shared.device = savedDevice
    }

    private func locale(_ code: String, _ device: String) -> Locale {
        AppLanguage.locale(for: code, device: Locale(identifier: device))
    }

    private func long(_ locale: Locale) -> String {
        instant.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: locale,
                                           calendar: locale.calendar, timeZone: utc))
    }

    private func numeric(_ locale: Locale) -> String {
        instant.formatted(Date.FormatStyle(date: .numeric, time: .omitted, locale: locale,
                                           calendar: locale.calendar, timeZone: utc))
    }

    private func shortTime(_ locale: Locale) -> String {
        instant.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale,
                                           calendar: locale.calendar, timeZone: utc))
    }

    private func latinDigitsOnly(_ text: String) -> Bool {
        text.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }.allSatisfy(\.isASCII)
    }

    // MARK: - The locale

    func testEnglishFollowsTheRegion() {
        XCTAssertEqual(long(locale("en", "en_IN")), "18 December 2026")
        XCTAssertEqual(numeric(locale("en", "en_IN")), "18/12/2026")
        XCTAssertEqual(long(locale("en", "en_US")), "December 18, 2026")
        XCTAssertEqual(numeric(locale("en", "en_US")), "12/18/2026")
        XCTAssertEqual(long(locale("en", "en_GB")), "18 December 2026")
        XCTAssertEqual(numeric(locale("en", "en_GB")), "18/12/2026")
        // The region of a phone set to another language still decides the order.
        XCTAssertEqual(long(locale("en", "hi_IN")), "18 December 2026")
    }

    func testHindiAndGujaratiKeepTheirWordsAndLatinDigits() {
        for device in ["en_US", "hi_IN"] {
            let text = long(locale("hi", device))
            XCTAssertTrue(text.contains("दिसंबर"), text)
            XCTAssertTrue(text.contains("18") && text.contains("2026"), text)
            XCTAssertTrue(latinDigitsOnly(text + numeric(locale("hi", device))), text)
        }
        XCTAssertEqual(numeric(locale("hi", "hi_IN")), "18/12/2026")
        XCTAssertEqual(numeric(locale("hi", "en_US")), "12/18/2026")
        for device in ["en_US", "gu_IN"] {
            let text = long(locale("gu", device))
            XCTAssertTrue(text.contains("ડિસેમ્બર"), text)
            XCTAssertTrue(latinDigitsOnly(text + numeric(locale("gu", device))), text)
        }
        XCTAssertEqual(locale("hi", "en_US").language.languageCode?.identifier, "hi")
        XCTAssertEqual(locale("gu", "gu_IN").language.languageCode?.identifier, "gu")
    }

    func testAPhoneWithNoRegionKeepsTodaysLocale() {
        XCTAssertEqual(locale("en", "fr").identifier, "en")
        XCTAssertEqual(locale("hi", "en").identifier, "hi@numbers=latn")
        XCTAssertEqual(long(locale("en", "fr")), "December 18, 2026")
    }

    func testTheCalendarIsAlwaysGregorian() {
        for device in ["en_IN@calendar=indian", "th_TH", "en_US@calendar=buddhist"] {
            let made = locale("en", device)
            XCTAssertEqual(made.calendar.identifier, .gregorian, device)
            XCTAssertEqual(long(made), device.hasPrefix("en_US") ? "December 18, 2026" : "18 December 2026")
        }
        // A formatter built from the locale alone takes the calendar from it.
        let formatter = DateFormatter()
        formatter.locale = locale("en", "th_TH")
        formatter.timeZone = utc
        formatter.setLocalizedDateFormatFromTemplate("dMMMMy")
        XCTAssertTrue(formatter.string(from: instant).contains("2026"))
    }

    func testTheClockFollowsTheRegion() {
        XCTAssertEqual(shortTime(locale("en", "en_GB")), "15:30")
        XCTAssertEqual(shortTime(locale("en", "en_US")).replacingOccurrences(of: "\u{202F}", with: " "), "3:30 PM")
    }

    func testTheAppLocaleReadsThePhone() {
        AppLanguage.shared.device = Locale(identifier: "en_IN")
        XCTAssertEqual(L10n.locale.region?.identifier, "IN")
        AppLanguage.shared.device = Locale(identifier: "en_US")
        XCTAssertEqual(L10n.locale.region?.identifier, "US")
    }

    // MARK: - Screens

    func testCompareDatesFollowsTheRegion() {
        let start = AppLanguage.shared.code
        defer { AppLanguage.shared.apply(code: start) }
        AppLanguage.shared.apply(code: "en")
        AppLanguage.shared.device = Locale(identifier: "en_IN")
        let india = CompareDatesSection.long("2026-12-18")
        AppLanguage.shared.device = Locale(identifier: "en_US")
        let us = CompareDatesSection.long("2026-12-18")
        XCTAssertEqual(india, "Fri, 18 December 2026")
        XCTAssertEqual(us, "Fri, December 18, 2026")
    }

    func testTheMatchCardClockFollowsTheRegion() {
        let start = AppLanguage.shared.code
        defer { AppLanguage.shared.apply(code: start) }
        AppLanguage.shared.apply(code: "en")
        AppLanguage.shared.device = Locale(identifier: "en_GB")
        XCTAssertEqual(MatchCardView.clockText("15:30"), "15:30")
        AppLanguage.shared.device = Locale(identifier: "en_US")
        XCTAssertEqual(MatchCardView.clockText("15:30")?.replacingOccurrences(of: "\u{202F}", with: " "), "3:30 PM")
        XCTAssertNil(MatchCardView.clockText("later"))
    }

    func testTheTransitDateFollowsTheRegion() {
        let start = AppLanguage.shared.code
        defer { AppLanguage.shared.apply(code: start) }
        AppLanguage.shared.apply(code: "en")
        let kolkata = TimeZone(identifier: "Asia/Kolkata")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = kolkata
        let day = calendar.date(from: DateComponents(year: 2027, month: 3, day: 5, hour: 9))!
        AppLanguage.shared.device = Locale(identifier: "en_IN")
        XCTAssertEqual(TransitScreen.longDate(day, timeZone: kolkata), "5 Mar 2027")
        AppLanguage.shared.device = Locale(identifier: "en_US")
        XCTAssertEqual(TransitScreen.longDate(day, timeZone: kolkata), "Mar 5, 2027")
    }

    /// The dasha line's month is in the app's language, and a period ending
    /// on the first of a month stays in that month.
    func testTheDashaMonthIsInTheAppsLanguage() {
        let start = AppLanguage.shared.code
        defer { AppLanguage.shared.apply(code: start) }
        AppLanguage.shared.device = Locale(identifier: "en_US")
        AppLanguage.shared.apply(code: "en")
        XCTAssertEqual(KundliView.dashaMonth("2032-04-01"), "Apr 2032")
        AppLanguage.shared.apply(code: "hi")
        let hindi = KundliView.dashaMonth("2032-04-01")
        XCTAssertTrue(hindi.contains("अप्रैल") && hindi.contains("2032"), hindi)
        XCTAssertEqual(KundliView.dashaMonth("soon"), "soon")
    }

    /// A calendar day stays the same day whatever the region: only the
    /// writing changes.
    func testABirthDateDoesNotMoveWithTheRegion() {
        let start = AppLanguage.shared.code
        defer { AppLanguage.shared.apply(code: start) }
        AppLanguage.shared.apply(code: "en")
        for device in ["en_US", "en_IN", "en_NZ", "en_CA"] {
            AppLanguage.shared.device = Locale(identifier: device)
            let text = CompareDatesSection.long("2027-01-01")
            XCTAssertTrue(text.contains("January 1,") || text.contains("1 January"), "\(device): \(text)")
            XCTAssertTrue(text.hasPrefix("Fri"), "\(device): \(text)")
        }
    }
}
