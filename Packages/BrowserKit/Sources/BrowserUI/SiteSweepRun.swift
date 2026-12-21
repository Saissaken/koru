#if DEBUG
import BrowserCore
import Foundation
import WebEngine

/// Launch with `-SiteSweep <report.json>` to load every site of `SiteSweep.sites` in a real tab,
/// one at a time, without signing in. Writes the JSON report under that file name, and the Markdown
/// table next to it (`report.md`), in the app's temporary folder (it prints `SITE SWEEP FILES:`),
/// then exits with 0. It exits with 1 only when the sweep itself breaks: a site that fails is a
/// line in the report. `.github/workflows/site-sweep.yml` runs it weekly.
@MainActor
enum SiteSweepRun {
    static var outputPath: String? { UserDefaults.standard.string(forKey: "SiteSweep") }
    static var isRequested: Bool { outputPath != nil }

    static func run(model: BrowserModel) {
        Task { @MainActor in
            do {
                guard let path = outputPath, !path.isEmpty else { throw SmokeTest.Failure(description: "-SiteSweep needs the report's path") }
                var results: [SiteSweep.Result] = []
                for site in SiteSweep.sites {
                    let result = try await visit(site, model: model)
                    let status = result.status.map(String.init) ?? "no status"
                    SmokeTest.say("  \(result.outcome.rawValue) \(site.name): \(status), " + String(format: "%.1f s", result.seconds)
                                  + " \(result.errors.joined(separator: "; "))")
                    results.append(result)
                }
                let environment = "Koru \(BrowserApplication.version), Safari \(WebEngine.safariVersion), "
                    + ProcessInfo.processInfo.operatingSystemVersionString
                let report = SiteSweep.Report(date: Date(), environment: environment, results: results)
                // The app is sandboxed and can't write to the path it was given, so the report goes in
                // its own temporary folder, named after that path; the workflow copies it out.
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("site-sweep", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let json = folder.appendingPathComponent(URL(fileURLWithPath: path).lastPathComponent)
                try SiteSweep.json(report).write(to: json, options: .atomic)
                let markdown = SiteSweep.markdown(report)
                try Data(markdown.utf8).write(to: json.deletingPathExtension().appendingPathExtension("md"), options: .atomic)
                SmokeTest.say(markdown)
                SmokeTest.say("SITE SWEEP FILES: \(folder.path)")
                SmokeTest.say("SITE SWEEP DONE")
                exit(0)
            } catch {
                SmokeTest.say("SITE SWEEP FAILED: \(error)")
                exit(1)
            }
        }
    }

    /// Opens the site in a new tab, waits for its load to end (or `SiteSweep.timeout`), reads what
    /// happened and closes the tab, so each site starts with the memory of a fresh one.
    private static func visit(_ site: SiteSweep.Site, model: BrowserModel) async throws -> SiteSweep.Result {
        let start = ContinuousClock.now
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string(site.url.absoluteString), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { throw SmokeTest.Failure(description: "no tab opened for \(site.name)") }
        let page = model.page(for: tab)
        let deadline = start + .seconds(SiteSweep.timeout)
        var sawLoading = false
        var ended = false
        while ContinuousClock.now < deadline {
            if page.webView.isLoading { sawLoading = true }
            // A load that never started (refused at once) counts as ended after a moment.
            let settled = !page.webView.isLoading && (sawLoading || ContinuousClock.now - start > .seconds(3))
            if page.state.failure != nil || page.state.certificateProblem != nil || settled {
                ended = true
                break
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        let elapsed = ContinuousClock.now - start
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18

        var errors: [String] = []
        if let failure = page.state.failure { errors.append("error page: \(failure)") }
        if let problem = page.state.certificateProblem { errors.append("certificate: \(problem)") }
        // Koru's own error page has no status of the site's; the navigation entry is the site's page.
        var status: Int?
        if errors.isEmpty {
            let report = NetworkReport.make(from: await page.networkEntries(), type: "navigation", documentStatus: page.documentStatus)
            status = report.entries.last?.status
        }
        var result = SiteSweep.Result(site: site, finalURL: page.webView.url ?? page.state.url, status: status, seconds: seconds,
                                      timedOut: !ended, crashes: page.webProcessTerminations, errors: errors)
        if site.isCall && errors.isEmpty {
            // Give a single-page app a moment to draw before reading what it says.
            try await Task.sleep(for: .seconds(3))
            result.pageText = await page.pageValue("return (document.body?.innerText ?? '').replace(/\\s+/g, ' ').trim().slice(0, 240)")
            result.camera = try await SmokeTest.cameraProbe(model: model, page: page)
            SmokeTest.say("    camera \(result.camera ?? "nil"); page: \(result.pageText ?? "nil")")
        }
        model.close(tab, undoable: false)
        return result
    }
}
#endif
