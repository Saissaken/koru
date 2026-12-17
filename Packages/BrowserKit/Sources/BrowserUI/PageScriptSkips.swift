import Foundation

/// Launch with `-SkipPageScripts webrtc-protection,koru` to leave scripts out of every page, so a
/// page benchmark (Speedometer) can measure what each one costs. `scripts/browser-bench/bench.py`
/// passes it; `.github/workflows/speed-bisect.yml` runs one variant per job (docs/PERFORMANCE.md).
///
/// Names: a feature's id (its scripts, handlers and rule lists), `koru` (Koru's own page scripts:
/// console, notifications, agents' frames, page signals, pop-up watch) and `all`. Nobody sets this in normal use: it's the same as turning features off.
enum PageScriptSkips {
    static let argument = "SkipPageScripts"

    /// What this launch leaves out, from the argument.
    static let current: Set<String> = parse(UserDefaults.standard.string(forKey: argument))

    static func parse(_ value: String?) -> Set<String> {
        Set((value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty })
    }

    static func skips(_ name: String, in skipped: Set<String> = current) -> Bool {
        skipped.contains("all") || skipped.contains(name)
    }
}
