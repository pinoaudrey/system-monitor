import Foundation

public enum CPUMath {
    public static func hostPercent(busyDelta: UInt64, totalDelta: UInt64) -> Double {
        guard totalDelta > 0 else { return 0 }
        return min(100, max(0, Double(busyDelta) / Double(totalDelta) * 100))
    }

    public static func processPercent(cpuNsDelta: UInt64, wallNsDelta: UInt64) -> Double {
        guard wallNsDelta > 0 else { return 0 }
        return max(0, Double(cpuNsDelta) / Double(wallNsDelta) * 100)
    }

    /// CPU time a process used since the previous sample, or nil when that is
    /// unknown. A process that started after the previous sample used all of
    /// its CPU time inside the window, so its delta is its whole total.
    public static func processDelta(cpuNs: UInt64, previousNs: UInt64?, startedSincePrevious: Bool) -> UInt64? {
        if startedSincePrevious { return cpuNs }
        guard let previousNs, cpuNs >= previousNs else { return nil }
        return cpuNs - previousNs
    }
}
