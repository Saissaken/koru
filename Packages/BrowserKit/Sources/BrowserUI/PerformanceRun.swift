#if DEBUG
import AppKit
import BrowserCore
import Darwin
import FeatureKit
import Foundation
import Network
import os
import WebEngine
import WebKit

/// Launch with `-Benchmark YES` to time the main flows of docs/PERFORMANCE.md in the real app,
/// then exit with 0, or 1 when a flow got slower than `-BenchmarkBaseline`.
///
///     Koru -Benchmark YES -BenchmarkBaseline64 "$(base64 < benchmarks/app-macos.json)"
///
/// Pages come from a small server on 127.0.0.1, so the network never adds noise. Each sample is
/// also an os_signpost interval (subsystem com.saissaken.koru, category Benchmark), so the same
/// run can be recorded in Instruments.
@MainActor
enum PerformanceRun {
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "Benchmark") }

    /// Allowed slowdown for flows whose baseline sets none. Shared macOS runners vary about 2× from
    /// run to run even on a local page, so the app gate only catches big regressions; trends are in
    /// the job summaries, and core benchmarks (Linux) carry the tight gates.
    static let tolerance = 3.0

    static let signposter = OSSignposter(subsystem: "com.saissaken.koru", category: "Benchmark")

    static func run(model: BrowserModel) {
        let launched = timeSinceProcessStart()
        Task { @MainActor in
            do {
                let report = isRestoreRequested
                    ? try await measureRestore(model: model, launched: launched)
                    : try await measure(model: model, launched: launched)
                exit(finish(report) ? 0 : 1)
            } catch {
                SmokeTest.say("BENCHMARK FAILED: \(error)")
                exit(1)
            }
        }
    }

    // MARK: Flows

    /// Collects metrics and logs each one as it's measured.
    @MainActor
    final class Recorder {
        private(set) var metrics: [PerformanceMetric] = []

        func record(_ name: String, _ values: [Double], unit: PerformanceUnit = .milliseconds) {
            let metric = PerformanceMetric(name: name, unit: unit, values: values)
            let range = values.count > 1
                ? ", \(PerformanceComparison.format(values.min() ?? 0)) to \(PerformanceComparison.format(values.max() ?? 0))" : ""
            SmokeTest.say("  \(name): median \(PerformanceComparison.format(metric.median)) \(unit.rawValue) (\(values.count) samples\(range))")
            metrics.append(metric)
        }
    }

    private static func measure(model: BrowserModel, launched: Double?) async throws -> PerformanceReport {
        let recorder = Recorder()
        recorder.record("app.calibration", Stopwatch.milliseconds(iterations: 15, warmup: 3, PerformanceCalibration.work))
        // Cold launch: process start to the window on screen, then to the first frame drawn.
        if let launched { recorder.record("app.launch.toWindow", [launched]) }
        await settle()
        if let interactive = timeSinceProcessStart() { recorder.record("app.launch.toInteractive", [interactive]) }
        recorder.record("app.memory.launch", [await settledFootprint()], unit: .megabytes)
        try await requireSteadyState(model)

        let site = try await LocalSite.start()
        defer { site.stop() }
        try await measurePageLoads(model, site, recorder)
        try await measureCommandBar(model, site, recorder)
        try await measureNewTabCost(model, site, recorder)
        try await measureTabSwitch(model, recorder)
        try await measureMemoryAndHibernation(model, site, recorder)
        try await measureProfileSwitch(model, site, recorder)
        try await measurePageOverhead(model, site, recorder)
        await SemanticEval.measure(recorder)
        await measureAsk(model, recorder)
        try await prepareRestore(model, site)
        return PerformanceReport(suite: "app", metrics: recorder.metrics, environment: environment())
    }

    /// Load page: the first one also starts WebKit's web content process.
    private static func measurePageLoads(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        let first = try await time("page.load.first") {
            try await model.run(CommandInvocation(.tabsOpen, ["text": .string(site.url(0).absoluteString), "newTab": .boolean(true)]))
            try await waitForPage(model, title: LocalSite.title(0))
        }
        recorder.record("app.page.load.first", [first])
        recorder.record("app.page.load", try await loadInPlace(model, site, from: 1))
    }

    /// Ten pages loaded one after another in the selected tab.
    private static func loadInPlace(_ model: BrowserModel, _ site: LocalSite, from first: Int) async throws -> [Double] {
        var loads: [Double] = []
        for i in first..<first + 10 {
            let started = Date().timeIntervalSince1970 * 1000
            var command = 0.0
            longestPoll = .zero
            loads.append(try await time("page.load") {
                command = try await time("page.load.command") {
                    try await model.run(CommandInvocation(.tabsOpen, ["text": .string(site.url(i).absoluteString), "newTab": .boolean(false)]))
                }
                try await waitForPage(model, title: LocalSite.title(i))
            })
            try await logLoadPhases(model, started: started, command: command, total: loads[loads.count - 1])
        }
        return loads
    }

    /// ⌘T: opening the bar, typing an address and Enter, and the suggestions for each keystroke.
    private static func measureCommandBar(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        var opens: [Double] = []
        for _ in 0..<20 {
            opens.append(try await time("commandBar.open") {
                model.newTab()
                await settle()
            })
            model.dismissCommandBar()
            await settle()
        }
        recorder.record("app.commandBar.open", opens)

        var opened: [Double] = []
        for i in 20..<30 {
            opened.append(try await time("commandBar.openURL") {
                model.newTab()
                await settle()
                let typed = site.url(i).absoluteString
                guard let firstSuggestion = model.suggestions(for: typed).first else { throw Failure("no suggestion for \(typed)") }
                model.perform(firstSuggestion)
                try await waitForPage(model, title: LocalSite.title(i))
            })
        }
        recorder.record("app.commandBar.openURL.toLoaded", opened)

        model.newTab()
        let phrase = "bench page 12"
        var keystrokes: [Double] = []
        for _ in 0..<5 {
            for end in phrase.indices {
                let text = String(phrase[...end])
                keystrokes.append(try await time("commandBar.keystroke") { _ = model.suggestions(for: text) })
            }
        }
        model.dismissCommandBar()
        recorder.record("app.commandBar.keystroke", keystrokes)
    }

    /// New tab with a page, then the same with every feature off, with each feature off in turn,
    /// and with the sidebar hidden.
    /// The differences say what features and the sidebar add to every new tab (docs/PERFORMANCE.md).
    private static func measureNewTabCost(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        recorder.record("app.tab.new.toLoaded", try await openAndClose(model, site, from: 300))

        let variants = featureVariants(model)
        for (index, variant) in variants.enumerated() where !variant.suffix.isEmpty {
            model.session.install(variant.features)
            recorder.record("app.tab.new.toLoaded\(variant.suffix)", try await openAndClose(model, site, from: 400 + index * 10))
        }
        model.session.install(variants[0].features)

        model.settings.isSidebarVisible = false
        await settle()
        recorder.record("app.tab.new.toLoaded.sidebarHidden", try await openAndClose(model, site, from: 340))
        model.settings.isSidebarVisible = true
        await settle()
    }

    /// Ten new tabs, each timed until its page loads, closed again so later flows see the same tabs.
    private static func openAndClose(_ model: BrowserModel, _ site: LocalSite, from first: Int) async throws -> [Double] {
        var samples: [Double] = []
        var opened: [Tab.ID] = []
        for number in first..<first + 10 {
            samples.append(try await time("tab.new") { try await openTab(model, site, number) })
            if let id = model.tabs.selectedID { opened.append(id) }
        }
        for id in opened { model.close(id) }
        await settle()
        return samples
    }

    /// Switch tab: between two loaded tabs, until the frame is drawn.
    private static func measureTabSwitch(_ model: BrowserModel, _ recorder: Recorder) async throws {
        let ids = model.tabs.tabs.map(\.id)
        guard ids.count >= 2 else { throw Failure("two tabs to switch between") }
        var switches: [Double] = []
        for i in 0..<30 {
            let target = i.isMultiple(of: 2) ? ids[ids.count - 2] : ids[ids.count - 1]
            switches.append(try await time("tab.switch") {
                model.select(target)
                await settle()
            })
        }
        recorder.record("app.tab.switch", switches)
    }

    /// Memory with N tabs, the app's own footprint and WebKit's web content processes apart, then
    /// every tab but the visible one goes to sleep, and a few wake up again.
    private static func measureMemoryAndHibernation(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        while model.tabs.tabs.count < 10 { try await openTab(model, site, model.tabs.tabs.count + 100) }
        recorder.record("app.memory.10tabs", [await settledFootprint()], unit: .megabytes)
        while model.tabs.tabs.count < 20 { try await openTab(model, site, model.tabs.tabs.count + 100) }
        for id in model.tabs.tabs.map(\.id) {
            model.select(id)
            await settle()
        }
        recorder.record("app.memory.20tabs", [await settledFootprint()], unit: .megabytes)
        // The processes of the tabs about to sleep are kept: WebKit may keep one alive for a while
        // after its page closes, and that memory is still the browser's.
        let contentProcesses = webContentProcesses(model)
        SmokeTest.say("  web content processes with 20 tabs: \(contentProcesses.count)")
        if !contentProcesses.isEmpty {
            recorder.record("app.memory.webContent.20tabs", [await settledFootprint { webContentFootprint(contentProcesses) }], unit: .megabytes)
        }

        let awakeBefore = model.awakePageCount
        let (hibernate, waits) = try await watchingMainThread {
            try await time("tab.hibernate") {
                await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
            }
        }
        guard model.awakePageCount < awakeBefore else { throw Failure("idle tabs hibernate") }
        recorder.record("app.tab.hibernate.20tabs", [hibernate])
        SmokeTest.say("    hibernation: main thread busy \(PerformanceComparison.format(waits.total)) ms of \(PerformanceComparison.format(hibernate)), longest \(PerformanceComparison.format(waits.longest)) ms")
        try await Task.sleep(for: .seconds(1))
        recorder.record("app.memory.20tabs.hibernated", [await settledFootprint()], unit: .megabytes)
        if !contentProcesses.isEmpty {
            let left = contentProcesses.union(webContentProcesses(model))
            let alive = left.filter { residentMemory(of: $0) != nil }
            SmokeTest.say("  web content processes after hibernation: \(alive.count)")
            recorder.record("app.memory.webContent.20tabs.hibernated", [await settledFootprint { webContentFootprint(left) }], unit: .megabytes)
        }

        var wakes: [Double] = []
        for tab in model.tabs.tabs.prefix(5) where model.tabs.selectedID != tab.id {
            let awake = model.awakePageCount
            wakes.append(try await time("tab.wake") {
                model.select(tab.id)
                try await waitUntil("\(tab.displayTitle) wakes up") { model.awakePageCount > awake }
                let page = model.page(for: tab.id)
                try await waitUntil("\(tab.displayTitle) reloads") { !page.state.isLoading && page.state.title == tab.title }
            })
        }
        recorder.record("app.tab.wake.toLoaded", wakes)
    }

    /// Switch profile: a second profile with one tab, back and forth.
    private static func measureProfileSwitch(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        let home = model.activeProfile.id
        model.addProfile()
        model.dismissCommandBar()
        let work = model.activeProfile.id
        try await openTab(model, site, 900)
        var switches: [Double] = []
        for i in 0..<10 {
            let target = i.isMultiple(of: 2) ? home : work
            switches.append(try await time("profile.switch") {
                model.switchProfile(to: target)
                await settle()
            })
        }
        recorder.record("app.profile.switch", switches)
    }

    // MARK: Helpers

    /// Flows are measured as a returning user sees them: no welcome tour on screen, and the ad
    /// blocker's rules compiled (on a clean install it downloads and compiles them at launch, which
    /// competes with every page load). The run stops rather than measure behind the tour or next to
    /// that compile. A failed download only logs: nothing compiles then, and the run must not
    /// depend on the internet.
    private static func requireSteadyState(_ model: BrowserModel) async throws {
        guard model.onboarding == nil else { throw Failure("the welcome tour is on screen: benchmarks measure the browser behind it") }
        // Left out with -SkipPageScripts, the ad blocker never builds: nothing to wait for.
        guard !PageScriptSkips.skips("adblock") else { return }
        struct AdBlockStatus: Decodable { var state: String }
        let clock = ContinuousClock()
        let start = clock.now
        var state = "loading"
        while state == "loading", clock.now - start < .seconds(150) {
            let text = try await model.run(CommandInvocation(.adblockStatus)).text
            state = try JSONDecoder().decode(AdBlockStatus.self, from: Data(text.utf8)).state
            if state == "loading" { try await Task.sleep(for: .milliseconds(250)) }
        }
        SmokeTest.say("  ad blocker \(state) after \(PerformanceComparison.format((clock.now - start).milliseconds)) ms")
        guard state != "loading" else { throw Failure("the ad blocker is still building its rules after 150 s") }
        await settle()
    }

    /// Splits a load the page's own Navigation Timing can see into: before WebKit started the
    /// navigation (Koru's policy and tab work), the page's own load, and after its load event until
    /// Koru's state said so. Only logged, to tell where a slow `app.page.load` spends its time.
    private static func logLoadPhases(_ model: BrowserModel, started: Double, command: Double, total: Double) async throws {
        guard let webView = model.session.selectedPage?.webView else { return }
        let script = "const n = performance.getEntriesByType('navigation')[0]; "
            + "return [performance.timeOrigin, n.fetchStart, n.responseEnd, n.domContentLoadedEventEnd, n.loadEventEnd];"
        guard let values = try await webView.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .page) as? [Double],
              values.count == 5 else { return }
        let before = values[0] - started
        let after = total - before - values[4]
        let parts = [("command", command), ("before navigation", before), ("fetch", values[1]), ("response", values[2]),
                     ("DOMContentLoaded", values[3]), ("load event", values[4]), ("after load", after)]
        SmokeTest.say("    load phases (longest main thread wait \(PerformanceComparison.format(longestPoll.milliseconds))): " + parts.map { "\($0.0) \(PerformanceComparison.format($0.1))" }.joined(separator: ", ") + " ms")
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    /// Times one sample, and marks it as a signpost interval for Instruments.
    private static func time(_ name: StaticString, _ body: () async throws -> Void) async throws -> Double {
        let interval = signposter.beginInterval(name)
        defer { signposter.endInterval(name, interval) }
        let clock = ContinuousClock()
        let start = clock.now
        try await body()
        return (clock.now - start).milliseconds
    }

    /// What Koru adds inside pages, where Speedometer and JetStream run: DOM and style work, plain
    /// JavaScript, and a page with 20 iframes (scripts that run in every frame pay 21 times). Each is
    /// measured with every feature on, every feature off, and each feature off in turn, in new tabs,
    /// since scripts and rule lists apply from the next load. Same WebKit as Safari, so any gap
    /// between the variants is Koru's own cost (docs/audits/PERFORMANCE_AUDIT.md).
    private static func measurePageOverhead(_ model: BrowserModel, _ site: LocalSite, _ recorder: Recorder) async throws {
        let variants = featureVariants(model)
        for (index, variant) in variants.enumerated() {
            model.session.install(variant.features)
            var dom: [Double] = []
            var script: [Double] = []
            var frames: [Double] = []
            for round in 0..<3 {
                let number = 600 + index * 10 + round
                try await openTab(model, site, number)
                dom.append(try await runInPage(model, LocalSite.domWorkload))
                script.append(try await runInPage(model, LocalSite.scriptWorkload))
                model.close(try selectedTab(model))
                frames.append(try await time("page.frames") {
                    try await model.run(CommandInvocation(.tabsOpen, ["text": .string(site.framesURL(number).absoluteString), "newTab": .boolean(true)]))
                    try await waitForPage(model, title: LocalSite.framesTitle(number))
                })
                model.close(try selectedTab(model))
                await settle()
            }
            recorder.record("app.page.dom\(variant.suffix)", dom)
            recorder.record("app.page.script\(variant.suffix)", script)
            recorder.record("app.page.frames20.toLoaded\(variant.suffix)", frames)
        }
        model.session.install(variants[0].features)
    }

    /// The features that are on (no suffix), none (`.featuresOff`), and each one off in turn
    /// (`.without.<id>`): the gaps between a flow's variants are what features cost it.
    private static func featureVariants(_ model: BrowserModel) -> [(suffix: String, features: [any BrowserFeature])] {
        let enabled = model.features.filter { model.isEnabled($0) }
        return [("", enabled), (".featuresOff", [])]
            + enabled.map { feature in (".without.\(feature.id)", enabled.filter { $0.id != feature.id }) }
    }

    private static func selectedTab(_ model: BrowserModel) throws -> Tab.ID {
        guard let id = model.tabs.selectedID else { throw Failure("a selected tab") }
        return id
    }

    /// Runs a workload in the selected page and returns the milliseconds it reports.
    private static func runInPage(_ model: BrowserModel, _ source: String) async throws -> Double {
        guard let webView = model.session.selectedPage?.webView else { throw Failure("a page to run the workload in") }
        let value = try await webView.callAsyncJavaScript(source, arguments: [:], in: nil, contentWorld: .page)
        guard let elapsed = value as? Double else { throw Failure("the workload reports its time") }
        return elapsed
    }

    /// Lets SwiftUI and AppKit apply the change and draw it: one run loop turn, a display, another turn.
    static func settle() async {
        await nextRunLoopTurn()
        for window in NSApp.windows where window.isVisible { window.displayIfNeeded() }
        await nextRunLoopTurn()
    }

    private static func nextRunLoopTurn() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    private static func openTab(_ model: BrowserModel, _ site: LocalSite, _ number: Int) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string(site.url(number).absoluteString), "newTab": .boolean(true)]))
        try await waitForPage(model, title: LocalSite.title(number))
    }

    private static func waitForPage(_ model: BrowserModel, title: String) async throws {
        try await waitUntil("\(title) loads") {
            guard let id = model.tabs.selectedID, let state = model.state(of: id) else { return false }
            return !state.isLoading && state.title == title
        }
    }

    /// Polls often, so the wait itself adds little to what's measured.
    private static func waitUntil(_ what: String, timeout: Duration = .seconds(20), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { throw Failure("timed out: \(what)") }
            let asleep = ContinuousClock.now
            try await Task.sleep(for: .milliseconds(2))
            longestPoll = max(longestPoll, ContinuousClock.now - asleep)
        }
    }

    /// The longest a 2 ms poll took to come back since it was reset: far longer means the main
    /// thread was busy, not WebKit.
    private static var longestPoll: Duration = .zero

    /// Milliseconds since the kernel started this process.
    static func timeSinceProcessStart() -> Double? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_starttime
        let started = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return (Date().timeIntervalSince1970 - started) * 1000
    }

    /// Memory after the app has been idle for a second: the lowest of three readings, so a
    /// passing cache or allocation burst doesn't count as a regression.
    private static func settledFootprint(_ read: @MainActor () -> Double = { footprint() }) async -> Double {
        try? await Task.sleep(for: .seconds(1))
        var readings: [Double] = []
        for _ in 0..<3 {
            readings.append(read())
            try? await Task.sleep(for: .milliseconds(250))
        }
        return readings.min() ?? 0
    }

    /// The app process's physical footprint, as Activity Monitor's Memory column shows it.
    private static func footprint() -> Double {
        var usage = rusage_info_current()
        let result = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_CURRENT, $0) }
        }
        guard result == 0 else { return 0 }
        return Double(usage.ri_phys_footprint) / 1_048_576
    }

    /// The web content processes drawing the active profile's awake tabs. They are XPC services
    /// that launchd starts for WebKit, not children of the app, so WebKit names them
    /// (`PageController.webProcessID`, the same reading as the task manager). Empty when this
    /// Mac's WebKit doesn't say.
    private static func webContentProcesses(_ model: BrowserModel) -> Set<pid_t> {
        Set(model.session.awakeIDs.compactMap { model.session.awakePage($0)?.webProcessID })
    }

    /// The resident memory of the processes still running, in MB. One that ended counts nothing.
    private static func webContentFootprint(_ processes: Set<pid_t>) -> Double {
        let bytes = processes.reduce(UInt64(0)) { $0 + (residentMemory(of: $1) ?? 0) }
        return Double(bytes) / 1_048_576
    }

    /// A process's resident memory in bytes, through `proc_pidinfo`. The sandbox lets the app read
    /// another process's task info but not its physical footprint: `proc_pid_rusage` fails for a
    /// web content process (seen on CI). Resident memory counts the pages each process shares with
    /// others (WebKit's libraries) in each one, so the sum is above what Activity Monitor shows;
    /// the drop when tabs sleep is the saving.
    private static func residentMemory(of pid: pid_t) -> UInt64? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return nil }
        return info.pti_resident_size
    }

    /// Runs `body` while a 2 ms timer on the main thread notes how late it fires: the longest wait
    /// and the sum of every wait past 4 ms, in milliseconds. A flow that waits on WebKit leaves the
    /// main thread free; one that is busy on it shows here.
    private static func watchingMainThread<T>(_ body: () async throws -> T) async rethrows -> (T, (longest: Double, total: Double)) {
        mainThreadWaits = (0, 0)
        let watcher = Task { @MainActor in
            while !Task.isCancelled {
                let asleep = ContinuousClock.now
                try? await Task.sleep(for: .milliseconds(2))
                let late = (ContinuousClock.now - asleep).milliseconds
                mainThreadWaits.longest = max(mainThreadWaits.longest, late)
                if late > 4 { mainThreadWaits.total += late - 2 }
            }
        }
        let result = try await body()
        watcher.cancel()
        await watcher.value
        return (result, mainThreadWaits)
    }

    private static var mainThreadWaits: (longest: Double, total: Double) = (0, 0)

    private static func environment() -> [String: String] {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return [
            "build": "debug",
            "cores": String(ProcessInfo.processInfo.activeProcessorCount),
            "memoryGB": String(ProcessInfo.processInfo.physicalMemory / 1_073_741_824),
            "macOS": "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            "version": BrowserApplication.version,
        ]
    }

    /// Writes the report and summary, compares with the baseline and says whether the run passed.
    /// The app is sandboxed, so the baseline comes in base64 as `-BenchmarkBaseline64`, and the
    /// files go to the app's temporary folder, printed as `BENCHMARK FILES: <folder>` for CI to copy.
    static func finish(_ report: PerformanceReport) -> Bool {
        let defaults = UserDefaults.standard
        let baseline = defaults.string(forKey: "BenchmarkBaseline64")
            .flatMap { Data(base64Encoded: $0) }
            .flatMap { try? PerformanceBaseline.decode($0) } ?? PerformanceBaseline()
        let comparison = PerformanceComparison(report: report, baseline: baseline, tolerance: tolerance)
        let table = comparison.markdown(title: "Performance: app (macOS, Debug build)")

        let folder = filesFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? report.encoded() { try? data.write(to: folder.appendingPathComponent("report.json"), options: .atomic) }
        try? Data(table.utf8).write(to: folder.appendingPathComponent("summary.md"), options: .atomic)

        SmokeTest.say(table)
        SmokeTest.say("Baseline: \(baseline.metrics.count) flows")
        for row in comparison.regressions {
            SmokeTest.say("::error::\(row.metric.name) got slower: \(row.metric.median) \(row.metric.unit.rawValue), baseline \(row.baseline ?? 0)")
        }
        SmokeTest.say("BENCHMARK FILES: \(folder.path)")
        SmokeTest.say(comparison.passed ? "BENCHMARK OK" : "BENCHMARK FAILED")
        return comparison.passed
    }
}

/// Serves numbered test pages on 127.0.0.1: `/page/7` has the title "Bench page 7".
/// Each page is about 100 KB of text and styles, like an article.
@MainActor
final class LocalSite {
    private let listener: NWListener
    let port: UInt16

    private init(listener: NWListener, port: UInt16) {
        self.listener = listener
        self.port = port
    }

    nonisolated static func title(_ number: Int) -> String { "Bench page \(number)" }

    func url(_ number: Int) -> URL { URL(string: "http://127.0.0.1:\(port)/page/\(number)")! }

    /// A page holding 20 iframes of small pages, like an article with ads and embeds.
    func framesURL(_ number: Int) -> URL { URL(string: "http://127.0.0.1:\(port)/frames/\(number)")! }
    nonisolated static func framesTitle(_ number: Int) -> String { "Bench frames \(number)" }

    /// DOM and style work like Speedometer's: build 500 rows with classes and links, force style
    /// and layout, empty the list, 20 times. Returns milliseconds.
    nonisolated static let domWorkload = """
        const root = document.createElement('div');
        document.body.appendChild(root);
        const start = performance.now();
        for (let round = 0; round < 20; round++) {
            const rows = document.createDocumentFragment();
            for (let i = 0; i < 500; i++) {
                const row = document.createElement('div');
                row.className = 'item row-' + (i % 7) + ' card';
                row.innerHTML = '<span class="title">Item ' + i + '</span> <a href="#item-' + i + '">open</a>';
                rows.appendChild(row);
            }
            root.appendChild(rows);
            void root.offsetHeight;
            root.textContent = '';
            void root.offsetHeight;
        }
        root.remove();
        return performance.now() - start;
        """

    /// Plain JavaScript like JetStream's: objects, arrays, strings and math, no DOM. Returns milliseconds.
    nonisolated static let scriptWorkload = """
        const start = performance.now();
        let total = 0;
        for (let round = 0; round < 40; round++) {
            const items = [];
            for (let i = 0; i < 5000; i++) items.push({ id: i, name: 'item' + i, value: Math.sqrt(i * round + 1) });
            items.sort((a, b) => b.value - a.value);
            total += items.reduce((sum, item) => sum + item.name.length + item.value, 0);
        }
        if (total < 0) throw new Error('unreachable');
        return performance.now() - start;
        """

    func stop() { listener.cancel() }

    static func start() async throws -> LocalSite {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        parameters.acceptLocalOnly = true
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { connection in serve(connection) }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let resumed = OSAllocatedUnfairLock(initialState: false)
            listener.stateUpdateHandler = { state in
                let outcome: Result<Void, any Error>? = switch state {
                case .ready: .success(())
                case .failed(let error): .failure(error)
                default: nil
                }
                guard let outcome, resumed.withLock({ done in defer { done = true }; return !done }) else { return }
                continuation.resume(with: outcome)
            }
            listener.start(queue: .global())
        }
        guard let port = listener.port?.rawValue else { throw PerformanceRun.Failure("the test site has no port") }
        return LocalSite(listener: listener, port: port)
    }

    private nonisolated static func serve(_ connection: NWConnection) {
        connection.start(queue: .global())
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
            let request = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
            connection.send(content: response(for: request), completion: .contentProcessed { _ in connection.cancel() })
        }
    }

    private nonisolated static func response(for request: String) -> Data {
        // "GET /page/7 HTTP/1.1"
        let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
        let number = path.split(separator: "/").last.flatMap { Int($0) } ?? 0
        if path.hasPrefix("/frames/") { return html(framesPage(number)) }
        if path.hasPrefix("/small/") { return html("<!doctype html><title>Frame \(number)</title><p>Embedded content \(number)</p>") }
        let paragraph = "<p>Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore "
            + "et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris.</p>\n"
        let body = """
            <!doctype html><html><head><meta charset="utf-8"><title>\(title(number))</title>
            <style>body { font: 16px -apple-system; max-width: 42em; margin: 2em auto; } p:nth-child(odd) { color: #333; }</style>
            </head><body><h1>\(title(number))</h1>
            \(String(repeating: paragraph, count: 450))
            </body></html>
            """
        return html(body)
    }

    private nonisolated static func framesPage(_ number: Int) -> String {
        let frames = (0..<20).map { "<iframe src=\"/small/\(number * 100 + $0)\" width=\"300\" height=\"100\"></iframe>" }
        return "<!doctype html><html><head><meta charset=\"utf-8\"><title>\(framesTitle(number))</title></head><body>"
            + frames.joined(separator: "\n") + "</body></html>"
    }

    private nonisolated static func html(_ body: String) -> Data {
        let bytes = Data(body.utf8)
        let head = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bytes.count)\r\n"
            + "Cache-Control: no-store\r\nConnection: close\r\n\r\n"
        return Data(head.utf8) + bytes
    }
}
#endif
