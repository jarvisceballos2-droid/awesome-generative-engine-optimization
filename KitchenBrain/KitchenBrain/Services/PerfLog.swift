import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(os)
import os
#endif

/// Timings for "Check my kitchen brain" and the console (PERF-16). Thread-safe; call from anywhere.
/// Foundation-only: the Darwin process start and the os.Logger line are behind `#if canImport`.
final class PerfLog: @unchecked Sendable {
    struct Entry: Hashable, Sendable {
        let name: String
        let milliseconds: Double
        let note: String
        let at: Date
    }

    static let shared = PerfLog()

    /// When the process started: on Apple platforms `kinfo_proc.kp_proc.p_un.__p_starttime` from
    /// sysctl CTL_KERN/KERN_PROC/KERN_PROC_PID (exact code in (d6)); elsewhere, or if sysctl fails, the first read.
    #if canImport(Darwin)
    static let processStart: Date = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        if sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 {
            let started = info.kp_proc.p_un.__p_starttime
            return Date(timeIntervalSince1970: Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000)
        }
        return Date()
    }()
    #else
    static let processStart: Date = Date()
    #endif

    /// "Release" or "Debug" (from `#if DEBUG`), plus ", debugger attached" when one is (sysctl P_TRACED).
    static var buildDescription: String {
        #if DEBUG
        let build = "Debug"
        #else
        let build = "Release"
        #endif
        return debuggerAttached ? build + ", debugger attached" : build
    }

    /// The most entries kept; older ones are dropped.
    private static let capacity = 100

    private let lock = NSLock()
    private var kept: [Entry] = []

    #if canImport(os)
    private let logger = Logger(subsystem: "KitchenBrain", category: "perf")
    #endif

    func log(_ name: String, milliseconds: Double, note: String = "") {
        let entry = Entry(name: name, milliseconds: milliseconds, note: note, at: Date())
        lock.lock()
        kept.append(entry)
        if kept.count > Self.capacity {
            kept.removeFirst(kept.count - Self.capacity)
        }
        lock.unlock()

        #if DEBUG
        let line = note.isEmpty
            ? "\(name) \(String(format: "%.0f", milliseconds)) ms"
            : "\(name) \(String(format: "%.0f", milliseconds)) ms (\(note))"
        #if canImport(os)
        logger.info("\(line, privacy: .public)")
        #else
        print(line)
        #endif
        #endif
    }

    func log(_ name: String, since start: Date, note: String = "") {
        log(name, milliseconds: Date().timeIntervalSince(start) * 1000, note: note)
    }

    /// Milliseconds since `processStart`.
    func sinceLaunch(_ name: String, note: String = "") {
        log(name, since: Self.processStart, note: note)
    }

    /// Oldest first, at most the last 100.
    func entries() -> [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return kept
    }

    /// The newest entry with this name.
    func last(_ name: String) -> Entry? {
        lock.lock()
        defer { lock.unlock() }
        return kept.last { $0.name == name }
    }

    /// sysctl's P_TRACED flag on this process (Apple platforms); false elsewhere or if sysctl fails.
    private static var debuggerAttached: Bool {
        #if canImport(Darwin)
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return false }
        return (info.kp_proc.p_flag & P_TRACED) != 0
        #else
        return false
        #endif
    }
}
