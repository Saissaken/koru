import Foundation

/// Launch with `-SkipPageScripts webrtc-protection,koru` to leave scripts out of every page, so a
/// page benchmark (Speedometer) can measure what each one costs. `scripts/browser-bench/bench.py`
/// passes it; `.github/workflows/speed-bisect.yml` runs one variant per job (docs/PERFORMANCE.md).
///
/// Names: a feature's id (its scripts, handlers and rule lists), `koru` (all of Koru's own page
/// scripts) or one of them (`koru-console`, `koru-notifications`, `koru-agent`, `koru-signals`,
/// `koru-popups`, `koru-passkeys`), and `all`. Two WebKit settings Koru turns on can be left off the same way:
/// `developer-extras` (Inspect Element) and `near-60fps` (pages draw near 60 fps). Nobody sets this in normal use: it's the same as turning features off.
public enum PageScriptSkips {
    public static let argument = "SkipPageScripts"

    /// What this launch leaves out. Launch arguments only, never saved defaults: a value left in
    /// Koru's preferences would turn protections off on every launch while Settings shows them on.
    public static let current: Set<String> = parse(value(in: ProcessInfo.processInfo.arguments))

    /// The value after `-SkipPageScripts` in a launch's arguments.
    static func value(in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "-" + argument), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    public static func parse(_ value: String?) -> Set<String> {
        Set((value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty })
    }

    public static func skips(_ name: String, in skipped: Set<String> = current) -> Bool {
        skipped.contains("all") || skipped.contains(name)
    }

    /// One of Koru's own page scripts, by its short name (`console`, `signals`…).
    public static func skipsOwn(_ name: String, in skipped: Set<String> = current) -> Bool {
        skips("koru", in: skipped) || skipped.contains("koru-" + name)
    }
}
