import AppKit
import Combine
import Darwin
import SysHUDCore

func cpuNs() -> UInt64 { clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) }

enum Bench {
    static func time(_ name: String, _ n: Int = 200, _ body: () -> Void) {
        for _ in 0..<5 { body() }
        let c = cpuNs()
        for _ in 0..<n { body() }
        print(String(format: "BENCH %@ cpu_us=%.1f n=%d", name, Double(cpuNs() - c) / Double(n) / 1000, n))
    }
    static func pids() -> [Int32] {
        var p = [Int32](repeating: 0, count: 5000)
        let n = proc_listallpids(&p, 20000)
        return p.prefix(Int(max(0, n))).filter { $0 > 0 }
    }
    static func usage<T>(_ type: T.Type, _ flavor: Int32, _ pids: [Int32]) {
        let p = UnsafeMutablePointer<T>.allocate(capacity: 1); defer { p.deallocate() }
        for pid in pids {
            p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { _ = proc_pid_rusage(pid, flavor, $0) }
        }
    }
    static func run() {
        let s = Sampler()
        var procs = s.sample().processes
        print("BENCH processes_readable=\(procs.count) all=\(pids().count)")
        for round in 1...3 {
            print("round \(round)")
            time("full_sample") { procs = s.sample().processes }
            #if NEW
            time("system_only") { _ = s.sampleSystem() }
            #endif
            time("grouping") {
                var o: [Int32] = []
                _ = AppGrouping.pinned(AppGrouping.groups(from: procs, sortByMemory: false), to: &o)
            }
            time("label_image") { _ = MenuBarLabel.image(title: "38% 21.4G", hot: false).cgImage(forProposedRect: nil, context: nil, hints: nil) }
            let all = pids()
            time("rusage_current") { usage(rusage_info_current.self, RUSAGE_INFO_CURRENT, all) }
            time("rusage_v0") { usage(rusage_info_v0.self, RUSAGE_INFO_V0, all) }
        }
    }
}

/// Opens the real panel in the runner's GUI session and logs what it holds.
enum Live {
    static var sink: AnyCancellable?
    static var opened = Date()
    static func ms() -> Int { Int(Date().timeIntervalSince(opened) * 1000) }
    static func rows(_ m: Monitor) -> String {
        m.displayGroups.prefix(3).map { String(format: "%@=%.0f%%", $0.name, $0.cpuPercent) }.joined(separator: " ")
    }
    static func click() {
        func find(_ v: NSView) -> NSButton? {
            if let b = v as? NSButton { return b }
            for s in v.subviews { if let b = find(s) { return b } }
            return nil
        }
        let b = NSApp.windows.filter { String(describing: type(of: $0)) == "NSStatusBarWindow" }
            .compactMap { $0.contentView.flatMap(find) }.first
        print("LIVE click button=\(b != nil)"); opened = Date(); b?.performClick(nil)
        print("LIVE windows \(NSApp.windows.map { "\(type(of: $0)):\($0.isVisible)" })")
    }
    static func body(_ m: Monitor) { print("LIVE +\(ms())ms body renders \(rows(m))") }
    static func start(_ m: Monitor) {
        setvbuf(stdout, nil, _IOLBF, 0)
        guard ProcessInfo.processInfo.environment["LIVE"] != nil else { return }
        for n in [NSWindow.didBecomeKeyNotification, NSWindow.didChangeOcclusionStateNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { x in
                let w = x.object as! NSWindow
                print("LIVE +\(ms())ms \(n.rawValue) \(type(of: w)) visible=\(w.isVisible)")
            }
        }
        sink = m.objectWillChange.sink { print("LIVE +\(ms())ms publish") }
        let kid = Process()
        kid.executableURL = URL(fileURLWithPath: "/usr/bin/yes"); kid.standardOutput = FileHandle.nullDevice
        func at(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
        at(14.0) { try? kid.run(); print("LIVE yes started") }
        at(17.3) { click() }
        for d in [0.02, 0.1, 0.3, 1, 1.9, 2.6, 4.6] { at(17.3 + d) { print("LIVE +\(ms())ms state \(rows(m))") } }
        at(22.5) { click(); print("LIVE closed") }
        at(35.2) { click() }
        for d in [0.02, 0.1, 0.3, 1, 2.6] { at(35.2 + d) { print("LIVE +\(ms())ms state \(rows(m))") } }
        at(39) { kid.terminate(); exit(0) }
    }
}

enum Var {
    static let v = ProcessInfo.processInfo.environment["VARIANT"] ?? ""
    static var sets = 0
    static var cache: [String: NSImage] = [:]
    static func image(title: String, hot: Bool) -> NSImage? {
        sets += 1
        if v == "nolabel" { return nil }
        if v == "cache" {
            if let i = cache["\(title)\(hot)"] { return i }
            let i = MenuBarLabel.image(title: title, hot: hot); cache["\(title)\(hot)"] = i; return i
        }
        return MenuBarLabel.image(title: title, hot: hot)
    }
    static func start() {
        guard let name = ProcessInfo.processInfo.environment["NAME"] else { return }
        setvbuf(stdout, nil, _IOLBF, 0)
        let secs = Double(ProcessInfo.processInfo.environment["SECS"] ?? "90")!
        var c: UInt64 = 0, n = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { c = cpuNs(); n = sets }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8 + secs) {
            print(String(format: "APP %@ cpu_ms=%.1f over_s=%.0f label_redraws=%d displays_asleep=%d",
                name, Double(cpuNs() - c) / 1e6, secs, sets - n, CGDisplayIsAsleep(CGMainDisplayID())))
            exit(0)
        }
    }
}
