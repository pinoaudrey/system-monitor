import XCTest
@testable import SysHUDCore

final class DisplayActivityTests: XCTestCase {
    func testAllDisplaysAsleepHidesTheLabel() {
        XCTAssertFalse(DisplayActivity.canShowLabel(displaysAsleep: [true]))
        XCTAssertFalse(DisplayActivity.canShowLabel(displaysAsleep: [true, true]))
    }

    func testOneAwakeDisplayIsEnough() {
        XCTAssertTrue(DisplayActivity.canShowLabel(displaysAsleep: [true, false]))
    }

    func testUnknownDisplayStateKeepsSampling() {
        XCTAssertTrue(DisplayActivity.canShowLabel(displaysAsleep: []))
    }
}
