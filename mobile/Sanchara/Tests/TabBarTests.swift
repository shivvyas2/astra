import XCTest
@testable import Sanchara

final class TabBarTests: XCTestCase {
    func testBarReadsAskTodayChartsLife() {
        XCTAssertEqual(MainTabView.Tab.bar, [.ask, .today, .kundli, .life])
    }

    func testChartsTabIsNamedForWhatItHolds() {
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: "AppleLanguages")
        let shared = UserDefaults(suiteName: ChartCache.appGroup)
        let mirror = shared?.object(forKey: AppLanguage.mirrorKey)
        let start = AppLanguage.shared.code
        defer {
            AppLanguage.shared.apply(code: start)
            defaults.set(before, forKey: "AppleLanguages")
            shared?.set(mirror, forKey: AppLanguage.mirrorKey)
        }

        AppLanguage.shared.apply(code: "en")
        XCTAssertEqual(MainTabView.Tab.kundli.title, "Charts")
        XCTAssertEqual(MainTabView.Tab.kundli.blurb, "Your birth chart, and every chart read from it.")

        AppLanguage.shared.apply(code: "hi")
        XCTAssertEqual(MainTabView.Tab.kundli.title, "कुंडली")
        AppLanguage.shared.apply(code: "gu")
        XCTAssertEqual(MainTabView.Tab.kundli.title, "કુંડળી")
    }
}
