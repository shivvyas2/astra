import XCTest
@testable import Sanchara

/// The birthday picker's bounds, on every calendar a phone can be set to.
/// "1 January 1900" built in a calendar whose years count from somewhere else
/// is a date centuries from now, and `lower...upper` traps when lower is
/// after upper: the form must never be built from the phone's own calendar.
@MainActor
final class BirthDateRangeTests: XCTestCase {

    private let gregorian = Calendar(identifier: .gregorian)
    private let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 21))!

    private let others: [Calendar.Identifier] = [.japanese, .islamic, .persian, .republicOfChina, .coptic, .chinese, .indian]

    func testTheOldConstructionReallyCrossedTheBoundsOnThoseCalendars() {
        // The diagnosis: year 1900 of these calendars is after today's date.
        let crossed = [Calendar.Identifier.japanese, .islamic, .persian, .republicOfChina, .coptic, .chinese].filter { id in
            let calendar = Calendar(identifier: id)
            let earliest = calendar.date(from: DateComponents(year: 1900, month: 1, day: 1))!
            let latest = calendar.date(byAdding: .year, value: -13, to: now)!
            return earliest > latest
        }
        XCTAssertEqual(crossed.count, 6)
    }

    func testTheRangeIsTheSameOnEveryDeviceCalendar() {
        let expected = IntakeStore.birthDateRange(deviceCalendar: gregorian, now: now, someoneElse: false)
        for id in others {
            let range = IntakeStore.birthDateRange(deviceCalendar: Calendar(identifier: id), now: now, someoneElse: false)
            XCTAssertEqual(range, expected, "\(id)")
            XCTAssertEqual(gregorian.component(.year, from: range.lowerBound), 1900, "\(id)")
            XCTAssertEqual(gregorian.component(.year, from: range.upperBound), 2013, "\(id)")
            XCTAssertLessThanOrEqual(range.lowerBound, range.upperBound, "\(id)")
        }
    }

    func testSomeoneElseMayBeBornUpToToday() {
        for id in [Calendar.Identifier.gregorian] + others {
            let range = IntakeStore.birthDateRange(deviceCalendar: Calendar(identifier: id), now: now, someoneElse: true)
            XCTAssertEqual(range.upperBound, now, "\(id)")
        }
    }

    func testTheRangeCannotTrapWhateverTheTwoDatesAre() {
        // A clock before 1913 puts the latest birthday before 1900.
        let early = gregorian.date(from: DateComponents(year: 1905, month: 6, day: 1))!
        let range = IntakeStore.birthDateRange(deviceCalendar: gregorian, now: early, someoneElse: false)
        XCTAssertLessThanOrEqual(range.lowerBound, range.upperBound)
    }

    func testTheDefaultBirthdayIsInsideTheRange() {
        for id in [Calendar.Identifier.gregorian] + others {
            let device = Calendar(identifier: id)
            let range = IntakeStore.birthDateRange(deviceCalendar: device, now: now, someoneElse: false)
            XCTAssertTrue(range.contains(IntakeStore.defaultBirthDate(deviceCalendar: device, now: now)), "\(id)")
        }
    }
}
