import Foundation

/// Decides when to read every process. That read makes several syscalls per
/// pid, and only the panel shows the result, so a closed panel does not need
/// it on every tick.
///
/// The closed panel still gets a slow baseline sample. Per-process CPU is a
/// delta, so the baseline is what lets the first sample after an open show a
/// real percentage (the average since the baseline) instead of 0%.
public struct ProcessSampleGate: Equatable, Sendable {
    /// Upper bound, give or take a tick, on the age of the baseline.
    public static let closedInterval: TimeInterval = 10
    /// A delta over a shorter window than this is mostly noise.
    public static let minimumInterval: TimeInterval = 0.5

    private var lastSampleAt: TimeInterval?

    public init() {}

    /// Decides whether to sample now, and records the sample when it says
    /// yes. `now` must come from a monotonic clock (system uptime), so that a
    /// wall-clock change cannot freeze the panel. This stays pure.
    public mutating func shouldSample(panelOpen: Bool, now: TimeInterval) -> Bool {
        let interval = panelOpen ? Self.minimumInterval : Self.closedInterval
        if let last = lastSampleAt, now - last < interval { return false }
        lastSampleAt = now
        return true
    }
}
