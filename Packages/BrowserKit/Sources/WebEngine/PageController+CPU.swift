import Darwin
import Foundation
import WebKit

/// The processor time and memory of a page's web content process, for finding background tabs
/// that burn CPU (BrowserCore's `CPUWatch`) and for the task manager (`TaskManager`).
extension PageController {
    /// The web content process drawing this page, when this Mac's WebKit says (WebKit SPI, checked
    /// before use). Nil also before the page has a process.
    public var webProcessID: pid_t? {
        guard webView.responds(to: NSSelectorFromString("_webProcessIdentifier")),
              let pid = (webView.value(forKey: "_webProcessIdentifier") as? NSNumber)?.int32Value, pid > 0
        else { return nil }
        return pid
    }

    /// Seconds of processor time a web process has used since it started, as Activity Monitor's
    /// CPU Time column shows it, through `proc_pidinfo`. Nil when macOS doesn't tell.
    public static func processorTime(of pid: pid_t) -> TimeInterval? {
        guard let info = taskInfo(of: pid) else { return nil }
        // Mach time units: nanoseconds on Intel, ticks on Apple silicon.
        let ticks = Double(info.pti_total_user + info.pti_total_system)
        return ticks * Self.machTimebase / 1_000_000_000
    }

    /// Bytes of memory a web process keeps in RAM (its resident size), through `proc_pidinfo`.
    /// The sandbox lets the app read another process's task info but not its physical footprint:
    /// `proc_pid_rusage` fails for a web content process (seen on CI). Resident memory also counts
    /// the pages a process shares with others (WebKit's libraries), so it reads above Activity
    /// Monitor's Memory column. Nil when macOS doesn't tell, or the process has ended.
    public static func residentMemory(of pid: pid_t) -> UInt64? {
        taskInfo(of: pid)?.pti_resident_size
    }

    private static func taskInfo(of pid: pid_t) -> proc_taskinfo? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return nil }
        return info
    }

    private static let machTimebase: Double = {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return timebase.denom == 0 ? 1 : Double(timebase.numer) / Double(timebase.denom)
    }()
}
