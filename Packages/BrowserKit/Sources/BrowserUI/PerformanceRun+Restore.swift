#if DEBUG
import BrowserCore
import Foundation
import WebEngine

/// Launch restoring 50 tabs (docs/PERFORMANCE.md). A launch is one per process, so it takes two:
/// the first benchmark run ends with 50 tabs in its profile, saved, and names its storage folder in
/// `restore-storage.txt`; a second launch with `-Benchmark YES -BenchmarkRestore YES` opens that
/// storage, times its own launch as `app.launch.restore50.*`, adds them to the first run's report
/// and compares the whole report with the baseline.
/// `iconSites` of the tabs are from other sites with their icon in the disk cache, as after
/// weeks of browsing; `app.launch.restore50.iconsShown` times them (performance audit P11).
///
///     Koru -Benchmark YES -BenchmarkBaseline64 "$BASELINE"
///     Koru -Benchmark YES -BenchmarkRestore YES -BenchmarkBaseline64 "$BASELINE"
extension PerformanceRun {
    static let restoredTabs = 50
    /// Restored tabs from sites of their own, each with its icon cached on disk.
    static let iconSites = 30
    /// The first icons waited for: about what the sidebar shows at once.
    static let iconsWaitedFor = 10
    /// Never asked for: the tabs aren't loaded, and their icons come from the disk cache.
    private static func iconSite(_ number: Int) -> URL { URL(string: "https://site\(number).koru-benchmark.invalid/")! }

    static var isRestoreRequested: Bool { isRequested && UserDefaults.standard.bool(forKey: "BenchmarkRestore") }

    /// Where the report, the summary and the restore note go: the app's temporary folder, the same
    /// for every launch of the sandboxed app.
    static var filesFolder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Benchmark", isDirectory: true) }

    private static var restoreNote: URL { filesFolder.appendingPathComponent("restore-storage.txt") }

    /// The storage the first run left with 50 tabs, for a `-BenchmarkRestore YES` launch. Nil
    /// otherwise, or when no first run left one.
    static var restoreStorage: URL? {
        guard isRestoreRequested, let path = try? String(contentsOf: restoreNote, encoding: .utf8) else { return nil }
        return URL(fileURLWithPath: path.trimmingCharacters(in: .whitespacesAndNewlines), isDirectory: true)
    }

    /// Fills the first profile to 50 tabs (they aren't waited for: a restored tab loads only when
    /// opened) and saves every profile to disk.
    static func prepareRestore(_ model: BrowserModel, _ site: LocalSite) async throws {
        if let home = model.profiles.profiles.first?.id { model.switchProfile(to: home) }
        guard let icon = IconPixels(width: 32, height: 32, rgba: Data(repeating: 0x80, count: 32 * 32 * 4)) else {
            throw Failure("couldn't make the benchmark's icon")
        }
        for number in 0..<iconSites {
            let page = iconSite(number)
            // In the cache before the tab exists, so its row finds it there and asks no server.
            FaviconStore.shared.cacheForBenchmark(icon, for: page)
            model.session.editTabs { _ = $0.open(Tab(url: page, title: "Site \(number)"), selecting: false) }
        }
        while model.tabs.tabs.count < restoredTabs {
            let address = site.url(1000 + model.tabs.tabs.count).absoluteString
            try await model.run(CommandInvocation(.tabsOpen, ["text": .string(address), "newTab": .boolean(true)]))
        }
        model.saveNow()
        try FileManager.default.createDirectory(at: filesFolder, withIntermediateDirectories: true)
        try Data(model.directory.path.utf8).write(to: restoreNote, options: .atomic)
        SmokeTest.say("  saved \(model.tabs.tabs.count) tabs for the restore launch")
    }

    /// The second launch: process start to the window, then to the first frame drawn, with the
    /// 50 tabs restored. Returns the first run's report with these added.
    static func measureRestore(model: BrowserModel, launched: Double?) async throws -> PerformanceReport {
        let recorder = Recorder()
        if let launched { recorder.record("app.launch.restore50.toWindow", [launched]) }
        await settle()
        if let interactive = timeSinceProcessStart() { recorder.record("app.launch.restore50.toInteractive", [interactive]) }
        guard restoreStorage != nil else { throw Failure("no storage from a first benchmark run to restore") }
        guard model.tabs.tabs.count >= restoredTabs else {
            throw Failure("\(restoredTabs) tabs restored at launch, found \(model.tabs.tabs.count)")
        }
        let iconPages = model.tabs.tabs.compactMap(\.url).filter { $0.host?.hasSuffix(".koru-benchmark.invalid") == true }
        guard iconPages.count >= iconSites else { throw Failure("\(iconSites) tabs with cached icons restored, found \(iconPages.count)") }
        try await waitForIcons(Array(iconPages.prefix(iconsWaitedFor)))
        if let shown = timeSinceProcessStart() { recorder.record("app.launch.restore50.iconsShown", [shown]) }
        let data = try Data(contentsOf: filesFolder.appendingPathComponent("report.json"))
        var report = try JSONDecoder().decode(PerformanceReport.self, from: data)
        report.metrics.removeAll { $0.name.hasPrefix("app.launch.restore50.") }
        report.metrics += recorder.metrics
        return report
    }

    /// Waits until each page's site icon is in memory, read from the disk cache.
    private static func waitForIcons(_ pages: [URL]) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !pages.allSatisfy({ FaviconStore.shared.image(for: $0) != nil }) {
            guard ContinuousClock.now < deadline else { throw Failure("cached site icons didn't show within 5 s") }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
#endif
