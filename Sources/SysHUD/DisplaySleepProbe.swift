import CoreGraphics
import SysHUDCore

/// Read on every tick instead of tracked through sleep and wake
/// notifications, so a missed notification cannot leave the label frozen.
enum DisplaySleepProbe {
    static func canShowLabel() -> Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return true }
        return DisplayActivity.canShowLabel(
            displaysAsleep: ids.prefix(Int(count)).map { CGDisplayIsAsleep($0) != 0 }
        )
    }
}
