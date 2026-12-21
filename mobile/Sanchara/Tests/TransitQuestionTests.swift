import XCTest
@testable import Sanchara

/// "Ask Astrya about this day" on the transit screen, and the starter about
/// yesterday in Ask: the question's words, which day it names, and when the
/// row is there.
@MainActor
final class TransitQuestionTests: XCTestCase {

    private let kolkata = TimeZone(identifier: "Asia/Kolkata")!
    private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    /// 20 December 2026, 15:45 in Kolkata.
    private var now: Date { date("2026-12-20T10:15:00Z") }

    private func locale(_ code: String, _ device: String) -> Locale {
        AppLanguage.locale(for: code, device: Locale(identifier: device))
    }

    private func text(_ day: Date, today: Date? = nil, _ locale: Locale? = nil) -> String {
        TransitQuestion.text(for: day, today: today ?? now, timeZone: kolkata, locale: locale ?? self.locale("en", "en_IN"))
    }

    // MARK: - The question

    func testToday() {
        XCTAssertEqual(text(date("2026-12-20T03:00:00Z")), "What does today's sky hold for me?")
    }

    func testAComingDay() {
        XCTAssertEqual(text(date("2027-03-05T06:30:00Z")), "What does the sky on 5 March 2027 hold for me?")
    }

    func testAPastDay() {
        XCTAssertEqual(text(date("2026-12-18T06:30:00Z")), "What did the sky on 18 December 2026 hold for me?")
    }

    func testYesterdayNamesItsDate() {
        XCTAssertEqual(text(date("2026-12-19T06:30:00Z")), "What did the sky on 19 December 2026 hold for me?")
    }

    /// 23:30 and 00:30 either side of midnight in Kolkata are different days
    /// there, whatever zone the phone is in.
    func testTheDayBoundaryIsTheModelsZone() {
        let before = date("2026-12-19T18:00:00Z") // 19 Dec 23:30 in Kolkata, 10:00 in Los Angeles
        let after = date("2026-12-19T19:00:00Z")  // 20 Dec 00:30 in Kolkata, 11:00 in Los Angeles
        XCTAssertEqual(text(before), "What did the sky on 19 December 2026 hold for me?")
        XCTAssertEqual(text(after), "What does today's sky hold for me?")
        // Today is decided in the model's zone too.
        XCTAssertEqual(text(date("2026-12-20T18:00:00Z"), today: after),
                       "What does today's sky hold for me?")
        // Just past midnight of the next Kolkata day is a coming day.
        XCTAssertEqual(text(date("2026-12-20T19:00:00Z"), today: after),
                       "What does the sky on 21 December 2026 hold for me?")
    }

    func testTheDeviceZoneDoesNotMatter() {
        let instant = date("2026-12-19T19:00:00Z")
        // Ask for the same instant with the model in Los Angeles: still 19 December.
        let text = TransitQuestion.text(for: instant, today: now, timeZone: losAngeles, locale: locale("en", "en_IN"))
        XCTAssertEqual(text, "What did the sky on 19 December 2026 hold for me?")
    }

    func testTheOrderFollowsTheRegion() {
        let day = date("2027-03-05T06:30:00Z")
        XCTAssertEqual(text(day, locale("en", "en_IN")), "What does the sky on 5 March 2027 hold for me?")
        XCTAssertEqual(text(day, locale("en", "en_US")), "What does the sky on March 5, 2027 hold for me?")
    }

    func testHindiAndGujaratiNameTheMonthInWordsWithLatinDigits() {
        let day = date("2027-03-05T06:30:00Z")
        for code in ["hi", "gu"] {
            let sentence = text(day, locale(code, "en_IN"))
            XCTAssertTrue(sentence.contains("2027"), sentence)
            XCTAssertTrue(sentence.contains("5"), sentence)
            XCTAssertFalse(sentence.contains("/"), sentence)
            XCTAssertNotEqual(sentence, text(day), "\(code) must be translated")
            let digits = sentence.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }
            XCTAssertTrue(digits.allSatisfy(\.isASCII), sentence)
            // The month is a word: the sentence has letters around the digits beyond the date.
            let monthless = sentence.replacingOccurrences(of: "2027", with: "").replacingOccurrences(of: "5", with: "")
            XCTAssertGreaterThan(monthless.filter(\.isLetter).count, 12, sentence)
        }
    }

    // MARK: - The row

    func testTheRowForToday() throws {
        let row = try XCTUnwrap(TransitQuestion.row(skyMoment: date("2026-12-20T03:00:00Z"), today: now,
                                                    timeZone: kolkata, canAsk: true, locale: locale("en", "en_IN")))
        XCTAssertEqual(row.title, "Ask Astrya about today")
        XCTAssertEqual(row.question, "What does today's sky hold for me?")
    }

    func testTheRowForAnotherDay() throws {
        let row = try XCTUnwrap(TransitQuestion.row(skyMoment: date("2026-12-18T06:30:00Z"), today: now,
                                                    timeZone: kolkata, canAsk: true, locale: locale("en", "en_IN")))
        XCTAssertEqual(row.title, "Ask Astrya about this day")
        XCTAssertEqual(row.question, "What did the sky on 18 December 2026 hold for me?")
    }

    func testNoRowWithoutASky() {
        XCTAssertNil(TransitQuestion.row(skyMoment: nil, today: now, timeZone: kolkata, canAsk: true,
                                         locale: locale("en", "en_IN")))
    }

    func testNoRowWithoutAWayToAsk() {
        XCTAssertNil(TransitQuestion.row(skyMoment: now, today: now, timeZone: kolkata, canAsk: false,
                                         locale: locale("en", "en_IN")))
    }

    // MARK: - The starter

    func testYesterdayStarterIsInTheVedicModeOnly() {
        XCTAssertTrue(SuggestionEngine.starters(for: .vedic).contains("What did yesterday hold for me?"))
        for mode in ChatMode.allCases where mode != .vedic {
            XCTAssertFalse(SuggestionEngine.starters(for: mode).contains("What did yesterday hold for me?"))
        }
    }

    func testStarterCountIsStillThree() {
        for mode in ChatMode.allCases {
            XCTAssertEqual(SuggestionEngine.starters(for: mode).count, 3)
        }
    }

    func testYesterdayStarterIsTranslated() {
        let expected = [
            "hi": "कल का दिन मेरे लिए कैसा रहा?",
            "gu": "ગઈકાલે મારા માટે શું રહ્યું?",
        ]
        for (code, text) in expected {
            let saved = AppLanguage.shared.code
            defer { AppLanguage.shared.apply(code: saved) }
            AppLanguage.shared.apply(code: code)
            let starters = SuggestionEngine.starters(for: .vedic)
            XCTAssertEqual(starters.count, 3)
            XCTAssertFalse(starters.contains("What did yesterday hold for me?"), "\(code) starter not translated")
            XCTAssertTrue(starters.contains(text), "\(code) starter should read \(text), got \(starters)")
        }
    }
}
