import Darwin
import Foundation

/// Private but long-stable libSystem SPI, the same responsibility data
/// Activity Monitor's app grouping uses. No public header; fine for an
/// ad-hoc-signed personal app, unusable for App Store distribution. If an
/// OS update ever drops it, the fallback is walking ppid to the nearest
/// .app ancestor.
@_silgen_name("responsibility_get_pid_responsible_for_pid")
private func responsibility_get_pid_responsible_for_pid(_ pid: pid_t) -> pid_t

/// Samples system-wide CPU/memory and per-process CPU/memory.
/// Stateful: CPU percentages are deltas against the previous call, so the
/// first sample() reports 0% CPU everywhere. The system and process halves
/// keep separate baselines, so they can run at different rates.
/// Not thread-safe; call from one queue.
public final class Sampler {
    /// Facts about a pid that cannot change while it lives, looked up once
    /// and carried forward. A nil uid means the lookup failed (e.g. a race
    /// with a process still spawning) and is retried next tick.
    private struct ProcIdentity {
        let name: String
        let uid: uid_t?
        let responsiblePid: Int32
    }

    private var prevHostTicks: (busy: UInt64, total: UInt64)?
    private var prevProcCPUNs: [Int32: UInt64] = [:]
    private var prevProcSampleAt: UInt64 = 0
    private var identityCache: [Int32: ProcIdentity] = [:]
    private let myUID = getuid()
    private let timebase: mach_timebase_info_data_t = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return tb
    }()

    public init() {}

    public func sample() -> (system: SystemSample, processes: [ProcessSample]) {
        (sampleSystem(), sampleProcesses())
    }

    /// Host CPU and memory only: a few syscalls, whatever the process count.
    public func sampleSystem() -> SystemSample {
        var system = SystemSample()
        if let ticks = hostTicks() {
            if let prev = prevHostTicks {
                system.cpuPercent = CPUMath.hostPercent(
                    busyDelta: ticks.busy &- prev.busy,
                    totalDelta: ticks.total &- prev.total
                )
            }
            prevHostTicks = ticks
        }
        system.usedMemory = usedMemory()
        return system
    }

    /// Reads every process. CPU percentages are averages since the previous
    /// call of this method, however long ago that was.
    public func sampleProcesses() -> [ProcessSample] {
        let now = mach_absolute_time()
        let wallNsDelta = prevProcSampleAt == 0 ? 0 : machToNs(now &- prevProcSampleAt)

        var processes: [ProcessSample] = []
        var nextProcCPUNs: [Int32: UInt64] = [:]
        var nextIdentityCache: [Int32: ProcIdentity] = [:]
        for pid in allPids() {
            guard let usage = rusage(pid) else { continue }
            let cpuNs = machToNs(usage.cpuMach)
            nextProcCPUNs[pid] = cpuNs
            var percent = 0.0
            if wallNsDelta > 0, let delta = CPUMath.processDelta(
                cpuNs: cpuNs,
                previousNs: prevProcCPUNs[pid],
                startedSincePrevious: usage.startMach > prevProcSampleAt
            ) {
                percent = CPUMath.processPercent(cpuNsDelta: delta, wallNsDelta: wallNsDelta)
            }
            let cached = identityCache[pid]
            let identity = ProcIdentity(
                name: cached?.name ?? lookupName(pid),
                uid: cached?.uid ?? uid(of: pid),
                responsiblePid: cached?.responsiblePid ?? responsiblePid(of: pid)
            )
            nextIdentityCache[pid] = identity
            processes.append(ProcessSample(
                pid: pid,
                name: identity.name,
                cpuPercent: percent,
                memoryBytes: usage.footprint,
                ownedByMe: identity.uid == myUID,
                responsiblePid: identity.responsiblePid
            ))
        }
        prevProcCPUNs = nextProcCPUNs
        identityCache = nextIdentityCache
        prevProcSampleAt = now
        return processes
    }

    private func machToNs(_ t: UInt64) -> UInt64 {
        t &* UInt64(timebase.numer) / UInt64(timebase.denom)
    }

    private func hostTicks() -> (busy: UInt64, total: UInt64)? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        let user = UInt64(info.cpu_ticks.0)
        let sys = UInt64(info.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2)
        let nice = UInt64(info.cpu_ticks.3)
        return (busy: user + sys + nice, total: user + sys + nice + idle)
    }

    /// App memory (internal minus purgeable) + wired + compressed, matching
    /// Activity Monitor's "Memory Used".
    private func usedMemory() -> UInt64 {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let page = UInt64(vm_page_size)
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let appPages = internalPages >= purgeable ? internalPages - purgeable : 0
        return (appPages + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    private func allPids() -> [Int32] {
        let needed = proc_listallpids(nil, 0)
        guard needed > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(needed) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.stride))
        guard filled > 0 else { return [] }
        return pids.prefix(Int(filled)).filter { $0 > 0 }
    }

    private func rusage(_ pid: Int32) -> (cpuMach: UInt64, footprint: UInt64, startMach: UInt64)? {
        var info = rusage_info_current()
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_CURRENT, $0) == 0
            }
        }
        guard ok else { return nil }
        return (info.ri_user_time &+ info.ri_system_time, info.ri_phys_footprint, info.ri_proc_start_abstime)
    }

    private func lookupName(_ pid: Int32) -> String {
        var pathBuf = [CChar](repeating: 0, count: Int(4 * MAXPATHLEN))
        if proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count)) > 0 {
            let path = String(cString: pathBuf)
            if let last = path.split(separator: "/").last, !last.isEmpty {
                return String(last)
            }
        }
        var nameBuf = [CChar](repeating: 0, count: 64)
        if proc_name(pid, &nameBuf, UInt32(nameBuf.count)) > 0 {
            return String(cString: nameBuf)
        }
        return "pid \(pid)"
    }

    private func responsiblePid(of pid: Int32) -> Int32 {
        let rp = responsibility_get_pid_responsible_for_pid(pid)
        return rp > 0 ? rp : pid
    }

    private func uid(of pid: Int32) -> uid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return info.pbi_uid
    }
}
