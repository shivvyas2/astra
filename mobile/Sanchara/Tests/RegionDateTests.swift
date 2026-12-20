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
        // The order is whatever the system gives Hindi in that region.
        for region in ["IN", "US"] {
            let system = Locale(identifier: "hi_\(region)@numbers=latn;calendar=gregorian")
            XCTAssertEqual(numeric(locale("hi", "en_\(region)")), numeric(system), region)
        }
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
        XCTAssertEqual(locale("gu", "en").identifier, "gu@numbers=latn")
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

    func testPhonesSetToOtherScriptsCalendarsAndOverrides() {
        // Saudi Arabia: Latin digits and the Gregorian year.
        let saudi = long(locale("en", "ar_SA"))
        XCTAssertTrue(latinDigitsOnly(saudi) && saudi.contains("2026"), saudi)
        // Thailand: 2026, not the Buddhist 2569.
        XCTAssertTrue(long(locale("en", "th_TH")).contains("2026"))
        XCTAssertFalse(long(locale("en", "th_TH")).contains("2569"))
        // A phone in Chinese: Hindi keeps no Han script.
        let chinese = locale("hi", "zh_Hans_CN")
        XCTAssertNotEqual(chinese.language.script?.identifier, "Hans")
        XCTAssertFalse(chinese.identifier.contains("Hans"), chinese.identifier)
        XCTAssertTrue(long(chinese).contains("दिसंबर"))
        // The 24-hour switch on a United States phone.
        XCTAssertEqual(shortTime(locale("en", "en_US@hours=h23")), "15:30")
        // A United States language with India chosen as the region:
        // `Locale.region` gives the override, so dates are day first.
        XCTAssertEqual(Locale(identifier: "en_US@rg=inzzzz").region?.identifier, "IN")
        XCTAssertEqual(locale("en", "en_US@rg=inzzzz").region?.identifier, "IN")
        XCTAssertEqual(numeric(locale("en", "en_US@rg=inzzzz")), "18/12/2026")
    }

    /// A long date has no era, even where the phone's own calendar is not
    /// the Gregorian one.
    func testALongDateHasNoEra() {
        let start = AppLanguage.shared.code
        defer { AppLanguage.shared.apply(code: start) }
        AppLanguage.shared.apply(code: "en")
        let expected = ["th_TH": "18 December 2026", "en_US": "December 18, 2026", "en_IN": "18 December 2026"]
        for (device, text) in expected {
            AppLanguage.shared.device = Locale(identifier: device)
            XCTAssertEqual(DailyReadingDay(date: "2026-12-18", readings: []).label, text, device)
            XCTAssertEqual(L10n.longDate(instant), text, device)
        }
    }

    /// The format styles the app shows dates with carry the app's Gregorian
    /// calendar, not the phone's.
    func testFormatStylesUseTheAppsCalendar() {
        AppLanguage.shared.device = Locale(identifier: "th_TH")
        let style = L10n.dateStyle(date: .abbreviated, time: .shortened)
        XCTAssertEqual(style.calendar.identifier, .gregorian)
        XCTAssertEqual(style.locale, L10n.locale)
        let parts = L10n.dateStyle(.dateTime.day().month(.abbreviated).year())
        XCTAssertEqual(parts.calendar.identifier, .gregorian)
        XCTAssertEqual(parts.locale, L10n.locale)
        let relative = L10n.relativeStyle(presentation: .named)
        XCTAssertEqual(relative.calendar.identifier, .gregorian)
        XCTAssertEqual(relative.locale, L10n.locale)
        XCTAssertTrue(instant.formatted(style).contains("2026"))
    }

    // MARK: - The cache

    func testTheLocaleIsBuiltOnceUntilSomethingChanges() {
        let language = AppLanguage.shared
        let start = language.code
        let builder = language.builder
        var builds = 0
        language.builder = { code, device in builds += 1; return builder(code, device) }
        defer {
            language.builder = builder
            language.apply(code: start)
        }
        language.apply(code: "en")
        language.device = Locale(identifier: "en_IN")
        _ = L10n.locale
        let first = builds
        _ = L10n.locale
        _ = L10n.string("Today")
        XCTAssertEqual(builds, first, "the same inputs must not build again")
        XCTAssertEqual(first, 1)

        NotificationCenter.default.post(name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        _ = L10n.locale
        XCTAssertEqual(builds, 2, "a region change builds again")

        language.apply(code: "hi")
        XCTAssertEqual(L10n.locale.language.languageCode?.identifier, "hi")
        XCTAssertEqual(builds, 3, "a language change builds again")

        language.device = Locale(identifier: "en_US")
        XCTAssertEqual(L10n.locale.region?.identifier, "US")
        XCTAssertEqual(builds, 4)
    }

    func testARegionChangeRedrawsWhatReadsTheLocale() {
        let changed = expectation(description: "observers told")
        withObservationTracking {
            _ = AppLanguage.shared.locale
        } onChange: {
            changed.fulfill()
        }
        NotificationCenter.default.post(name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        wait(for: [changed], timeout: 2)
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
        let zone = NSTimeZone.default
        defer { NSTimeZone.default = zone }
        for place in ["America/Los_Angeles", "Pacific/Auckland"] {
            NSTimeZone.default = TimeZone(identifier: place)!
            for device in ["en_US", "en_IN", "en_NZ", "en_CA"] {
                AppLanguage.shared.device = Locale(identifier: device)
                for text in [CompareDatesSection.long("2027-01-01"),
                             DailyReadingDay(date: "2027-01-01", readings: []).label] {
                    XCTAssertTrue(text.contains("January 1,") || text.contains("1 January"), "\(place) \(device): \(text)")
                }
                XCTAssertTrue(CompareDatesSection.long("2027-01-01").hasPrefix("Fri"), "\(place) \(device)")
                XCTAssertEqual(KundliView.dashaMonth("2032-04-01").prefix(3), "Apr", "\(place) \(device)")
            }
        }
    }
}
