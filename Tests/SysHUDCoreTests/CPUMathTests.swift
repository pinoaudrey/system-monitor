import XCTest
@testable import SysHUDCore

final class CPUMathTests: XCTestCase {
    func testHostPercent() {
        XCTAssertEqual(CPUMath.hostPercent(busyDelta: 50, totalDelta: 200), 25)
        XCTAssertEqual(CPUMath.hostPercent(busyDelta: 0, totalDelta: 200), 0)
        XCTAssertEqual(CPUMath.hostPercent(busyDelta: 200, totalDelta: 200), 100)
    }

    func testHostPercentZeroTotal() {
        XCTAssertEqual(CPUMath.hostPercent(busyDelta: 10, totalDelta: 0), 0)
    }

    func testHostPercentClamps() {
        XCTAssertEqual(CPUMath.hostPercent(busyDelta: 300, totalDelta: 200), 100)
    }

    func testProcessPercent() {
        XCTAssertEqual(
            CPUMath.processPercent(cpuNsDelta: 1_000_000_000, wallNsDelta: 2_000_000_000),
            50
        )
    }

    func testProcessPercentZeroWall() {
        XCTAssertEqual(CPUMath.processPercent(cpuNsDelta: 1_000, wallNsDelta: 0), 0)
    }

    func testProcessPercentCanExceed100() {
        // Multi-threaded process: 4s of CPU over 2s of wall clock = 200% of one core.
        XCTAssertEqual(
            CPUMath.processPercent(cpuNsDelta: 4_000_000_000, wallNsDelta: 2_000_000_000),
            200
        )
    }

    func testProcessDeltaAgainstPreviousSample() {
        XCTAssertEqual(CPUMath.processDelta(cpuNs: 900, previousNs: 400, startedSincePrevious: false), 500)
    }

    func testProcessDeltaCountsAllCPUOfANewProcess() {
        XCTAssertEqual(CPUMath.processDelta(cpuNs: 900, previousNs: nil, startedSincePrevious: true), 900)
        // A reused pid must not be compared with the old process.
        XCTAssertEqual(CPUMath.processDelta(cpuNs: 900, previousNs: 400, startedSincePrevious: true), 900)
    }

    func testProcessDeltaUnknownWithoutABaseline() {
        XCTAssertNil(CPUMath.processDelta(cpuNs: 900, previousNs: nil, startedSincePrevious: false))
        XCTAssertNil(CPUMath.processDelta(cpuNs: 300, previousNs: 400, startedSincePrevious: false))
    }
}
