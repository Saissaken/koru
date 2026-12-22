#if DEBUG
import AppKit
import BrowserCore
import Foundation

/// Launch with `-ExtensionCheck YES` to install every extension of `SupportedExtensions.tested`
/// from the Chrome Web Store, check that each one starts, print a Markdown table and exit:
/// 0 when every one ran, 1 otherwise. CI runs it on every Mac build.
@MainActor
enum ExtensionCheck {
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "ExtensionCheck") }

    private struct Listed: Decodable {
        var id: String
        var name: String
        var version: String
        var isRunning: Bool
        var error: String?
        var warnings: [String]
    }

    private struct Row {
        var name: String
        var version = "–"
        var installed = false
        var running = false
        var seconds: Double = 0
        var problem = ""
        var warnings = 0
    }

    static func run(model: BrowserModel) {
        Task { @MainActor in
            let rows = await check(model: model)
            say("| Extension | Version | Installed | Runs | Install time | WebKit notes | Problem |")
            say("|---|---|---|---|---|---|---|")
            for row in rows {
                say("| \(row.name) | \(row.version) | \(row.installed ? "✓" : "✗") | \(row.running ? "✓" : "✗") | "
                    + String(format: "%.1f s", row.seconds) + " | \(row.warnings) | \(row.problem) |")
            }
            let failed = rows.filter { !$0.running }
            say(failed.isEmpty ? "EXTENSION CHECK PASSED" : "EXTENSION CHECK FAILED: \(failed.map(\.name).joined(separator: ", "))")
            exit(failed.isEmpty ? 0 : 1)
        }
    }

    private static func check(model: BrowserModel) async -> [Row] {
        // A page, so the profile's extensions start.
        _ = try? await model.run(CommandInvocation(.tabsOpen, ["text": .string("https://example.com"), "newTab": .boolean(true)]))
        var rows: [Row] = []
        for supported in SupportedExtensions.tested {
            var row = Row(name: supported.name)
            let start = ContinuousClock.now
            do {
                _ = try await model.run(CommandInvocation(.extensionsInstall, ["source": .string(supported.id)]))
                row.installed = true
            } catch {
                row.problem = String(describing: error)
            }
            row.seconds = seconds(since: start)
            if row.installed {
                // Pages made from now on carry the controller once an extension is on. Another
                // address than the first page's: opening an open page only goes to its tab (#207).
                if rows.allSatisfy({ !$0.installed }) {
                    _ = try? await model.run(CommandInvocation(.tabsOpen, ["text": .string("https://example.org"), "newTab": .boolean(true)]))
                }
                let deadline = ContinuousClock.now + .seconds(30)
                while ContinuousClock.now < deadline {
                    if let listed = await listed(supported.id, in: model), listed.isRunning || listed.error != nil {
                        row.version = listed.version
                        row.running = listed.isRunning
                        row.warnings = listed.warnings.count
                        if let error = listed.error { row.problem = error }
                        for warning in listed.warnings { say("  note for \(supported.name): \(warning)") }
                        break
                    }
                    try? await Task.sleep(for: .milliseconds(300))
                }
                if !row.running, row.problem.isEmpty { row.problem = "didn't start within 30 seconds" }
            }
            say("  \(row.running ? "✓" : "✗") \(supported.name) \(row.problem)")
            rows.append(row)
        }
        for supported in SupportedExtensions.tested {
            _ = try? await model.run(CommandInvocation(.extensionsRemove, ["extension": .string(supported.id)]))
        }
        return rows
    }

    private static func listed(_ id: String, in model: BrowserModel) async -> Listed? {
        guard let text = try? await model.run(CommandInvocation(.extensionsList)).text else { return nil }
        return (try? JSONDecoder().decode([Listed].self, from: Data(text.utf8)))?.first { $0.id == id }
    }

    private static func seconds(since start: ContinuousClock.Instant) -> Double {
        let elapsed = ContinuousClock.now - start
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    }

    private static func say(_ line: String) { SmokeTest.say(line) }
}
#endif
