import XCTest
@testable import SysHUDCore

final class ProcessSampleGateTests: XCTestCase {
    func testFirstSampleRunsWithThePanelClosed() {
        var gate = ProcessSampleGate()
        XCTAssertTrue(gate.shouldSample(panelOpen: false, now: 100))
    }

    func testClosedPanelSamplesOnlyAtTheBaselineInterval() {
        var gate = ProcessSampleGate()
        let sampled = stride(from: 100.0, to: 130.0, by: 2.0).filter {
            gate.shouldSample(panelOpen: false, now: $0)
        }
        XCTAssertEqual(sampled, [100, 110, 120])
    }

    func testOpenPanelSamplesEveryTick() {
        var gate = ProcessSampleGate()
        for now in stride(from: 100.0, to: 110.0, by: 2.0) {
            XCTAssertTrue(gate.shouldSample(panelOpen: true, now: now))
        }
    }

    func testOpeningSamplesWithoutWaitingForTheBaseline() {
        var gate = ProcessSampleGate()
        _ = gate.shouldSample(panelOpen: false, now: 100)
        XCTAssertFalse(gate.shouldSample(panelOpen: false, now: 102))
        XCTAssertTrue(gate.shouldSample(panelOpen: true, now: 102.7))
    }

    func testOpeningRightAfterASampleKeepsThatSample() {
        var gate = ProcessSampleGate()
        _ = gate.shouldSample(panelOpen: false, now: 100)
        XCTAssertFalse(gate.shouldSample(panelOpen: true, now: 100.1))
        XCTAssertTrue(gate.shouldSample(panelOpen: true, now: 100.5))
    }
}
