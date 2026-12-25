import Foundation

/// Processes rolled up under the app macOS holds responsible for them, so
/// the panel can show "Cursor 240%" instead of fifteen anonymous node
/// workers.
public struct AppGroup: Identifiable, Sendable {
    public let responsiblePid: Int32
    public let name: String
    /// Sums across members, Activity Monitor style.
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    /// Whether killing the responsible process is allowed: it must have been
    /// sampled and belong to the current user. Members stay individually
    /// killable regardless.
    public let ownedByMe: Bool
    public let members: [ProcessSample]

    public var id: Int32 { responsiblePid }
    public var isSolo: Bool { members.count == 1 }
}

public enum AppGrouping {
    /// Groups by responsible pid and sorts groups and members by the chosen
    /// key, descending. The group is named after the responsible process
    /// itself; when that process wasn't sampled (already exited, or not
    /// visible to us), the heaviest member lends its name.
    public static func groups(from processes: [ProcessSample], sortByMemory: Bool) -> [AppGroup] {
        let groups = Dictionary(grouping: processes, by: \.responsiblePid).map { rpid, members in
            let leader = members.first { $0.pid == rpid }
            let sortedMembers = sorted(members, byMemory: sortByMemory)
            return AppGroup(
                responsiblePid: rpid,
                name: leader?.name ?? sortedMembers[0].name,
                cpuPercent: members.reduce(0) { $0 + $1.cpuPercent },
                memoryBytes: members.reduce(0) { $0 + $1.memoryBytes },
                ownedByMe: leader?.ownedByMe ?? false,
                members: sortedMembers
            )
        }
        return sortByMemory
            ? groups.sorted { $0.memoryBytes > $1.memoryBytes }
            : groups.sorted { $0.cpuPercent > $1.cpuPercent }
    }

    /// The rows to show, in an order that holds still between ticks, so no
    /// row moves under a click on its kill button.
    ///
    /// The first `limit` groups fill the list and keep their slots. A group
    /// that climbs into the top half of the ranking later joins below them,
    /// and shows for as long as it ranks in the top `limit`. The gap between
    /// the two ranks stops a group at the edge from coming and going. So the
    /// list holds at most twice `limit` rows. Vanished ids stay in `order` and
    /// reclaim their slot if the app returns.
    public static func pinned(_ groups: [AppGroup], to order: inout [Int32], limit: Int) -> [AppGroup] {
        let byId = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })
        var live = order.compactMap { byId[$0] }
        let known = Set(order)
        for (rank, group) in groups.enumerated() where !known.contains(group.id) {
            guard live.count < limit || rank < limit / 2 else { break }
            live.append(group)
            order.append(group.id)
        }
        let top = Set(groups.prefix(limit).map(\.id))
        return live.prefix(limit) + live.dropFirst(limit).filter { top.contains($0.id) }
    }

    private static func sorted(_ members: [ProcessSample], byMemory: Bool) -> [ProcessSample] {
        byMemory
            ? members.sorted { $0.memoryBytes > $1.memoryBytes }
            : members.sorted { $0.cpuPercent > $1.cpuPercent }
    }
}
