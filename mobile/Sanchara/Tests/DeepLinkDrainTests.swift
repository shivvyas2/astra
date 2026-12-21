import XCTest
@testable import Sanchara

@MainActor
final class DeepLinkDrainTests: XCTestCase {

    /// The tab view drains once when it appears and again on each return to
    /// the foreground. A queued destination is taken from storage the first
    /// time, so the second drain finds nothing and it is handled once.
    func testADestinationIsHandedOverOnce() {
        DeepLink.shared.pending = nil
        DeepLink.shared.queueKundli()
        DeepLink.shared.drain()
        XCTAssertEqual(DeepLink.shared.pending, .kundli)
        DeepLink.shared.pending = nil
        DeepLink.shared.drain()
        XCTAssertNil(DeepLink.shared.pending, "the foreground drain after the appear drain finds nothing")
    }
}
