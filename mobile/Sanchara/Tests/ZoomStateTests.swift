import XCTest
@testable import Sanchara

/// The arithmetic behind pinch, pan and double-tap on a chart.
final class ZoomStateTests: XCTestCase {
    private let side: CGFloat = 300

    func testPinchPastTheMaximumStopsAtThree() {
        var zoom = ZoomState()
        zoom.pinch(to: 5, side: side)
        XCTAssertEqual(zoom.scale, 3)
    }

    func testPinchBelowOneStopsAtOneWithNoOffset() {
        var zoom = ZoomState()
        zoom.pinch(to: 2, side: side)
        zoom.drag(by: CGSize(width: 40, height: 40), side: side)
        zoom.pinch(to: 0.5, side: side)
        XCTAssertEqual(zoom.scale, 1)
        XCTAssertEqual(zoom.offset, .zero)
    }

    func testDragAtScaleOneChangesNothing() {
        var zoom = ZoomState()
        zoom.drag(by: CGSize(width: 80, height: -80), side: side)
        XCTAssertEqual(zoom, ZoomState())
    }

    func testDragClampsToHalfTheExtraSizeOnEachAxis() {
        var zoom = ZoomState()
        zoom.pinch(to: 2, side: side)
        zoom.drag(by: CGSize(width: 900, height: -900), side: side)
        XCTAssertEqual(zoom.offset, CGSize(width: 150, height: -150))
    }

    func testToggleGoesOneTwoOneAndResetsTheOffset() {
        var zoom = ZoomState()
        zoom.toggle(side: side)
        XCTAssertEqual(zoom.scale, 2)
        zoom.drag(by: CGSize(width: 60, height: 60), side: side)
        zoom.toggle(side: side)
        XCTAssertEqual(zoom.scale, 1)
        XCTAssertEqual(zoom.offset, .zero)
    }

    func testPinchingBackInReclampsTheOffset() {
        var zoom = ZoomState()
        zoom.pinch(to: 2, side: side)
        zoom.drag(by: CGSize(width: 900, height: 900), side: side)
        zoom.pinch(to: 1.5, side: side)
        XCTAssertEqual(zoom.offset, CGSize(width: 75, height: 75))
    }

    func testToggleFromAPinchedScaleReturnsToOne() {
        var zoom = ZoomState()
        zoom.pinch(to: 2.5, side: side)
        zoom.toggle(side: side)
        XCTAssertEqual(zoom.scale, 1)
        XCTAssertEqual(zoom.offset, .zero)
    }

    func testFittingToASmallerSideReclampsTheOffset() {
        var zoom = ZoomState()
        zoom.pinch(to: 2, side: side)
        zoom.drag(by: CGSize(width: 900, height: -900), side: side)
        zoom.fit(side: 200)
        XCTAssertEqual(zoom.offset, CGSize(width: 100, height: -100))
    }
}
